#!/usr/bin/env python3
"""PRISME — produit le PNG maître de l'icône depuis la source vectorielle.

    python3 tools/make_icon.py                       # -> assets/prisme-icon-1024.png
    python3 tools/make_icon.py --preview /tmp/apercu # + aperçus 512/128/64/32

Le dessin ne vit qu'à un seul endroit : assets/prisme-icon.svg. Ce script le relit
et le rastérise (supersampling 4×, LANCZOS). Il ne connaît que les primitives de la
source : rect arrondi, path en lignes droites, dégradés linéaires et radiaux. Une
primitive non couverte est une ERREUR explicite — jamais un maître silencieusement faux.

Dépendance : Pillow (python3 -m pip install pillow). C'est l'outil de fabrication du
maître ; la construction du .icns, elle, ne demande que sips + iconutil (déjà présents
sur macOS sans Xcode), voir mac/build_dmg.sh.
"""
from __future__ import annotations

import argparse
import hashlib
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

try:
    from PIL import Image, ImageChops, ImageDraw
except ImportError:                                    # pragma: no cover
    sys.exit("Pillow est requis : python3 -m pip install pillow")

RACINE = Path(__file__).resolve().parent.parent
SOURCE = RACINE / "assets" / "prisme-icon.svg"
SORTIE = RACINE / "assets" / "prisme-icon-1024.png"
SS = 4                       # supersampling
TAILLE = 1024
PREVIEW = (512, 128, 64, 32)


# ── couleurs & dégradés ─────────────────────────────────────────────────────
def hexa(v: str) -> tuple[float, float, float, float]:
    v = v.strip().lstrip("#")
    if len(v) == 3:
        v = "".join(c * 2 for c in v)
    if len(v) != 6:
        raise ValueError(f"couleur non reconnue : {v!r}")
    return (int(v[0:2], 16) / 255, int(v[2:4], 16) / 255, int(v[4:6], 16) / 255, 1.0)


def premultiplier(c: tuple[float, float, float, float]) -> tuple[float, float, float, float]:
    r, g, b, a = c
    return (r * a, g * a, b * a, a)


def melange_stops(stops, t: float):
    """Interpolation en premultiplié : les dégradés vers le transparent ne verdissent pas."""
    if t <= stops[0][0]:
        return stops[0][1]
    if t >= stops[-1][0]:
        return stops[-1][1]
    for (o0, c0), (o1, c1) in zip(stops, stops[1:]):
        if o0 <= t <= o1:
            f = 0.0 if o1 == o0 else (t - o0) / (o1 - o0)
            p0, p1 = premultiplier(c0), premultiplier(c1)
            p = tuple(a + (b - a) * f for a, b in zip(p0, p1))
            return (p[0] / p[3], p[1] / p[3], p[2] / p[3], p[3]) if p[3] > 1e-6 else (0, 0, 0, 0)
    return stops[-1][1]


def degrades(racine) -> dict:
    defs = racine.find("{http://www.w3.org/2000/svg}defs")
    out: dict[str, dict] = {}
    if defs is None:
        return out
    for n in list(defs):
        tag = n.tag.split("}")[-1]
        if tag not in ("linearGradient", "radialGradient"):
            raise SystemExit(f"make_icon : {SOURCE.name} — « {tag} » dans defs n'est pas couvert "
                             "(ajoute-le ici, ou retire-le du SVG).")
        stops = []
        for s in list(n):
            if s.tag.split("}")[-1] != "stop":
                continue
            c = hexa(s.get("stop-color", "#000"))
            a = float(s.get("stop-opacity", s.get("opacity", "1")))
            stops.append((float(s.get("offset", "0")), (c[0], c[1], c[2], c[3] * a)))
        stops.sort(key=lambda x: x[0])
        if not stops:
            raise SystemExit(f"make_icon : dégradé sans stop dans {SOURCE.name}.")
        out[n.get("id")] = {
            "type": tag,
            "coords": [float(n.get(k, d)) for k, d in
                       (("x1", "0"), ("y1", "0"), ("x2", "1"), ("y2", "0"),
                        ("cx", ".5"), ("cy", ".5"), ("r", ".5"))],
            "stops": stops,
        }
    return out


def tuile_degrade(g: dict, w: int, h: int) -> Image.Image:
    """Petite image du dégradé (résolution modeste : c'est lisse), étirée ensuite."""
    n = 192
    img = Image.new("RGBA", (n, n))
    px = img.load()
    if g["type"] == "linearGradient":
        x0, y0, x1, y1 = g["coords"][:4]
        vx, vy = (x1 - x0), (y1 - y0)
        norm = (vx * vx + vy * vy) or 1.0
        for j in range(n):
            for i in range(n):
                u, v = i / (n - 1) - x0, j / (n - 1) - y0
                t = (u * vx + v * vy) / norm
                r, gg, b, a = melange_stops(g["stops"], t)
                px[i, j] = (round(r * 255), round(gg * 255), round(b * 255), round(a * 255))
    else:
        cx, cy, rad = g["coords"][4:7]
        for j in range(n):
            for i in range(n):
                u, v = i / (n - 1) - cx, j / (n - 1) - cy
                t = min(1.0, ((u * u + v * v) ** 0.5) / (rad or 1e-6))
                r, gg, b, a = melange_stops(g["stops"], t)
                px[i, j] = (round(r * 255), round(gg * 255), round(b * 255), round(a * 255))
    return img.resize((max(1, w), max(1, h)), Image.LANCZOS)


# ── géométrie ───────────────────────────────────────────────────────────────
def chemin_points(d: str) -> list[tuple[float, float]]:
    """Chemins en lignes droites seulement (M/L/H/V absolus, Z ferme). Tolère « M243 452 »."""
    d = re.sub(r"([MLHVZmlhvz])", r" \1 ", d.replace(",", " "))
    tok = d.split()
    pts, cur, i = [], (0.0, 0.0), 0
    while i < len(tok):
        c = tok[i]
        if c != c.upper():
            raise SystemExit(f"make_icon : segment relatif « {c} » non couvert dans {SOURCE.name}. "
                             "N'utilise que M/L/H/V/Z en absolu.")
        if c in ("M", "L"):
            x, y = float(tok[i + 1]), float(tok[i + 2])
            cur = (x, y); pts.append(cur); i += 3
        elif c == "H":
            cur = (float(tok[i + 1]), cur[1]); pts.append(cur); i += 2
        elif c == "V":
            cur = (cur[0], float(tok[i + 1])); pts.append(cur); i += 2
        elif c == "Z":
            i += 1
        else:
            raise SystemExit(f"make_icon : segment « {c} » non couvert dans {SOURCE.name}. "
                             "N'utilise que M/L/H/V/Z (lignes droites).")
    if len(pts) < 3:
        raise SystemExit(f"make_icon : chemin dégénéré dans {SOURCE.name}.")
    return pts


def bbox(pts) -> tuple[float, float, float, float]:
    xs = [p[0] for p in pts]; ys = [p[1] for p in pts]
    return min(xs), min(ys), max(xs), max(ys)


def peindre(toile: Image.Image, forme: tuple, fill: str, opacity: float,
            defs: dict) -> Image.Image:
    """Renvoie le CALQUE de la forme, en straight RGBA. L'appelant compose avec
    Image.alpha_composite : « paste » remplace les pixels sous un masque opaque, il ne
    compose pas — c'est ainsi que le topLight effaçait la tuile d'encre."""
    if fill.startswith("url(#"):
        gid = fill[5:-1]
        if gid not in defs:
            raise SystemExit(f"make_icon : dégradé « {gid} » introuvable dans {SOURCE.name}.")
        g = defs[gid]
    else:
        g = None

    taille = toile.size
    masque = Image.new("L", taille, 0)
    d = ImageDraw.Draw(masque)
    if forme[0] == "rect":
        x, y, w, h, rx = (v * SS for v in forme[1])
        d.rounded_rectangle((x, y, x + w, y + h), radius=rx, fill=255)
        bx0, by0, dims = int(x), int(y), (max(1, int(w)), max(1, int(h)))
    else:
        pts = [(px * SS, py * SS) for px, py in forme[1]]
        d.polygon(pts, fill=255)
        x0, y0, x1, y1 = bbox(forme[1])
        bx0, by0 = int(x0 * SS), int(y0 * SS)
        dims = (max(1, int((x1 - x0) * SS)), max(1, int((y1 - y0) * SS)))

    if g is None:                                   # aplat
        r, gg, b, a = hexa(fill)
        calque = Image.new("RGBA", taille, (round(r * 255), round(gg * 255), round(b * 255),
                                            round(a * 255 * 255)))
    else:                                           # dégradé, posé dans sa boîte
        plein = Image.new("RGBA", taille, (0, 0, 0, 0))
        plein.paste(tuile_degrade(g, *dims), (bx0, by0))
        calque = plein

    if True:
        # le masque de forme (× opacity) pilote l'ALPHA du calque : source-over strict. TOUJOURS, aplat
        # opaque compris (1.0.2) : sans masque, un aplat d'opacité 1 couvrait toute la toile, coins compris.
        m = masque.point(lambda v: round(v * opacity))
        r_, g_, b_, a_ = calque.split()
        calque = Image.merge("RGBA", (r_, g_, b_, ImageChops.multiply(a_, m)))
    return calque


# ── lecture de la source ────────────────────────────────────────────────────
def formes(racine):
    for n in list(racine):
        tag = n.tag.split("}")[-1]
        if tag in ("defs", "title", "desc"):
            continue
        op = float(n.get("opacity", "1"))
        fill = n.get("fill", "")
        if not fill:
            raise SystemExit(f"make_icon : « {tag} » sans fill dans {SOURCE.name}.")
        if n.get("stroke") or n.get("filter") or n.get("mask") or n.get("clip-path"):
            raise SystemExit(f"make_icon : stroke/filter/mask non couvert sur « {tag} » dans "
                             f"{SOURCE.name} — règle du projet : pas de liseré, des fonds.")
        if tag == "rect":
            yield (("rect", (float(n.get("x", 0)), float(n.get("y", 0)),
                             float(n.get("width", 0)), float(n.get("height", 0)),
                             float(n.get("rx", 0)))), fill, op)
        elif tag == "path":
            yield (("path", chemin_points(n.get("d", ""))), fill, op)
        else:
            raise SystemExit(f"make_icon : primitive « {tag} » non couverte dans {SOURCE.name}.")


# Points de contrôle : (x, y, « dedans » | « dehors », pourquoi). « dedans » = un pixel de
# la tuile où ne passe AUCUN motif : il doit être opaque, sinon le fond s'est fait effacer.
CONTROLES = (
    (160, 512, "dedans", "bord gauche de la tuile, à mi-hauteur"),
    (512, 900, "dedans", "bas de la tuile (elle finit à y=924), sous les lames"),
    (860, 860, "dedans", "bas droit de la tuile, hors lames"),
    (512, 120, "dedans", "haut de la tuile, sous le topLight"),
    (700, 220, "dedans", "angle haut droit, loin du faisceau"),
    (40, 40, "dehors", "coin du canevas, hors tuile"),
    (984, 984, "dehors", "coin opposé, hors tuile"),
    (110, 110, "dehors", "dans le carré mais hors du coin arrondi"),
    (914, 110, "dehors", "idem côté droit"),
)


def controles(maitre: Image.Image) -> None:
    px = maitre.load()
    fautes = []
    for x, y, genre, pourquoi in CONTROLES:
        a = px[x, y][3]
        if genre == "dedans" and a < 250:
            fautes.append(f"({x},{y}) {pourquoi} : alpha {a}, attendu opaque — le fond a été effacé")
        if genre == "dehors" and a > 0:
            fautes.append(f"({x},{y}) {pourquoi} : alpha {a}, attendu transparent")
    if fautes:
        raise SystemExit("make_icon : contrôles d\u2019icône ÉCHOUÉS\n  - " + "\n  - ".join(fautes))
    print(f"contrôles : {sum(1 for c in CONTROLES if c[2] == 'dedans')} points de tuile opaques, "
          f"{sum(1 for c in CONTROLES if c[2] == 'dehors')} coins hors forme ✓")

    # Empreinte consignée : un rastériseur qui change de comportement ne doit pas passer
    # le voyant « rec » : le centre du triangle interieur doit porter du vermillon vif,
    # et il ne doit pas baver au-dela (un point qui disparaitrait a 16 px serait invisible)
    r, g, b, a = maitre.getpixel((512, 585))
    if not (a > 250 and r > 170 and g < 130 and b < 110):
        raise SystemExit(f"make_icon : le voyant vermillon est absent au centre (rgba {r},{g},{b},{a}).")
    for xy in [(300, 300), (700, 720), (512, 700)]:
        rr, gg, bb, aa = maitre.getpixel(xy)
        if aa > 250 and rr > 170 and gg < 130 and bb < 110:
            raise SystemExit(f"make_icon : du vermillon hors du voyant en {xy} — le point bave.")
    print("contrôles : tuile opaque ✓ · coins transparents ✓ · voyant vermillon centré ✓")

    empreinte = hashlib.sha256(maitre.tobytes()).hexdigest()
    f = RACINE / "assets" / "prisme-icon.sha256"
    if f.exists():
        attendu = f.read_text(encoding="utf-8").split()[0]
        if attendu != empreinte:
            raise SystemExit(
                f"make_icon : le maître ne correspond plus à l'empreinte consignée.\n"
                f"  consignée : {attendu}\n  obtenu    : {empreinte}\n"
                f"  Si le changement est voulu (nouveau dessin) : echo {empreinte} > {f.relative_to(RACINE)}")
    else:
        f.write_text(empreinte + "\n", encoding="utf-8")
        print(f"empreinte consignée : {f.relative_to(RACINE)}")


def generer(sortie: Path) -> Image.Image:
    if not SOURCE.exists():
        sys.exit(f"make_icon : source absente — {SOURCE}")
    racine = ET.parse(SOURCE).getroot()
    if (racine.get("width"), racine.get("height")) != (str(TAILLE), str(TAILLE)):
        raise SystemExit(f"make_icon : {SOURCE.name} doit être un carré de {TAILLE}."
                         f" (ici {racine.get('width')}×{racine.get('height')}).")
    defs = degrades(racine)
    toile = Image.new("RGBA", (TAILLE * SS, TAILLE * SS), (0, 0, 0, 0))
    for forme, fill, op in formes(racine):
        toile = Image.alpha_composite(toile, peindre(toile, forme, fill, op, defs))
    maitre = toile.resize((TAILLE, TAILLE), Image.LANCZOS)
    sortie.parent.mkdir(parents=True, exist_ok=True)
    maitre.save(sortie, "PNG")
    controles(maitre)          # jamais optionnel : un fond effacé doit faire échouer la fabrication
    return maitre


def planche(maitre: Image.Image, sortie: Path) -> None:
    """Planche de contrôle : tailles RÉELLES (aucun agrandissement) sur quatre fonds.
    Un aperçu agrandi ne permet pas de juger le 32 px — c'est ce qu'on voit dans le Dock."""
    tailles = (128, 64, 32, 16)
    fonds = ["#FFFFFF", "#EDE6D9", "#8A8F95", "#32333A", "#0B1013"]
    ligne, marge = 168, 16
    p = Image.new("RGB", (marge + sum(tailles) + 3 * 40 + 24, marge * 2 + len(fonds) * ligne), "#181818")
    d = ImageDraw.Draw(p)
    for i, bg in enumerate(fonds):
        y = marge + i * ligne
        d.rectangle((marge, y, p.width - marge, y + ligne - 24), fill=bg)
        x = marge + 24
        for t in tailles:
            ic = maitre.resize((t, t), Image.LANCZOS)
            p.paste(ic, (x, y + ligne - 24 - t - 8), ic)
            d.text((x, y + ligne - 20), f"{t}px", fill=(150, 150, 150))
            x += t + 40
    p.save(sortie)


def main() -> None:
    ap = argparse.ArgumentParser(description="fabrique le PNG maître depuis le SVG")
    ap.add_argument("--out", default=str(SORTIE))
    ap.add_argument("--preview", metavar="REP", help="répertoire d'aperçus (512/128/64/32)")
    ap.add_argument("--planche", action="store_true",
                    help="écrit assets/icone-controle.png (tailles réelles, 4 fonds)")
    a = ap.parse_args()

    out = Path(a.out)
    maitre = generer(out)
    octets = out.read_bytes()
    print(f"maître : {out.relative_to(RACINE)} · {maitre.size[0]}×{maitre.size[1]} · "
          f"{len(octets) / 1024:.0f} Ko")
    print(f"sha256 : {hashlib.sha256(octets).hexdigest()[:32]}…")

    # garde-fous : le maître doit être opaque au centre, transparent hors du carré arrondi
    c = maitre.getpixel((512, 512)); coin = maitre.getpixel((6, 6))
    if c[3] != 255:
        raise SystemExit("make_icon : le centre du maître n'est pas opaque — géométrie fausse.")
    if coin[3] != 0:
        raise SystemExit("make_icon : le coin du maître n'est pas transparent — "
                         "le hors-carré doit être transparent (sinon macOS dessine son propre fond).")
        # (les contrôles sont faits par generer, inconditionnellement)

    if a.planche:
        p = RACINE / "assets" / "icone-controle.png"
        planche(maitre, p)
        print(f"planche : {p.relative_to(RACINE)} (128/64/32/16 px, 5 fonds clair→sombre, sans agrandissement)")

    if a.preview:
        rep = Path(a.preview); rep.mkdir(parents=True, exist_ok=True)
        for t in PREVIEW:
            maitre.resize((t, t), Image.LANCZOS).save(rep / f"prisme-{t}.png")
        print(f"aperçus : {rep} ({', '.join(str(t) for t in PREVIEW)} px)")


if __name__ == "__main__":
    main()
