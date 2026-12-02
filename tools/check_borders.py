#!/usr/bin/env python3
"""PRISME — contrôle de la règle « aucune bordure pour délimiter une surface ».

    python3 tools/check_borders.py [fichier ...]

Règle du projet : un plan se distingue par son FOND, jamais par un trait. Seuls sont
autorisés :
  * `border-radius` (ce n'est pas un trait) ;
  * `outline` sur `:focus-visible` (état d'accessibilité, pas un séparateur) ;
  * une bordure `transparent` employée comme forme (la flèche de la tête de lecture) ;
  * côté Swift, tout `.stroke` marqué d'un commentaire `EXEMPT:` sur la même ligne
    (le fond facetté et le logo sont des DESSINS, pas des contours de surface).

Le script sort en code 1 à la première entorse : `tools/make_standalone.py` l'appelle
avant chaque publication, donc une bordure ne peut pas revenir en silence.
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

RACINE = Path(__file__).resolve().parent.parent
CIBLES = ["app.css", "index.html", "standalone.html",
          "mac/Sources/Prisme/Interface.swift", "mac/Sources/Prisme/Controls.swift",
          "mac/Sources/Prisme/PrismeApp.swift", "mac/Sources/Prisme/Engine.swift"]

# déclarations CSS tolérées : rayon, valeur nulle, transparente, ou anneau de focus
OK_CSS = re.compile(r"border(-\w+)?\s*:\s*(0\b|transparent|[\d.]+px solid transparent|none)", re.I)
FOCUS = re.compile(r":focus-visible|:focus\b")


def css(fichier: Path) -> list[str]:
    fautes = []
    for i, ligne in enumerate(fichier.read_text(encoding="utf-8").splitlines(), 1):
        if "border-radius" in ligne and "border:" not in ligne and "border-" not in ligne.replace("border-radius", ""):
            continue
        for m in re.finditer(r"border(-[a-z]+)?\s*:\s*([^;{}]+)", ligne, re.I):
            if m.group(0).startswith("border-radius"):
                continue
            if OK_CSS.search(m.group(0)):
                continue
            if FOCUS.search(ligne):
                continue
            fautes.append(f"{fichier.relative_to(RACINE)}:{i}: {m.group(0).strip()} → {m.group(2).strip()[:48]}")
        for m in re.finditer(r"(outline)\s*:\s*(?!none)[^;{}]+", ligne, re.I):
            if not FOCUS.search(ligne):
                fautes.append(f"{fichier.relative_to(RACINE)}:{i}: outline hors focus-visible")
    return fautes


def swift(fichier: Path) -> list[str]:
    fautes = []
    for i, ligne in enumerate(fichier.read_text(encoding="utf-8").splitlines(), 1):
        if ".stroke" in ligne or re.search(r"\.border\(", ligne):
            if "EXEMPT:" in ligne:
                continue
            fautes.append(f"{fichier.relative_to(RACINE)}:{i}: trait non marqué — "
                          f"{ligne.strip()[:70]}")
    return fautes


def html(fichier: Path) -> list[str]:
    """Attributs style="…" ET CSS inliné dans <style> : un standalone régénéré de travers
    ne doit pas pouvoir passer inaperçu."""
    fautes = []
    texte = fichier.read_text(encoding="utf-8")
    lignes = texte.splitlines()
    for i, ligne in enumerate(lignes, 1):
        for m in re.finditer(r'style="[^"]*border(?!-radius)[^"]*"', ligne, re.I):
            if not OK_CSS.search(m.group(0)):
                fautes.append(f"{fichier.relative_to(RACINE)}:{i}: bordure en style en ligne")
    for bloc in re.finditer(r"<style[^>]*>(.*?)</style>", texte, re.S | re.I):
        depart = texte[:bloc.start()].count("\n") + 1
        corps = bloc.group(1)
        for j, l in enumerate(corps.splitlines(), depart):
            for m in re.finditer(r"border(-[a-z]+)?\s*:\s*([^;{}]+)", l, re.I):
                if m.group(0).lower().startswith("border-radius") or OK_CSS.search(m.group(0)):
                    continue
                if FOCUS.search(l):
                    continue
                fautes.append(f"{fichier.relative_to(RACINE)}:{j}: bordure dans le CSS inliné "
                              f"→ {m.group(2).strip()[:40]}")
    return fautes


def main() -> None:
    cibles = [Path(a) for a in sys.argv[1:]] or [RACINE / c for c in CIBLES]
    fautes: list[str] = []
    for f in cibles:
        if not f.exists():
            continue
        rel = f.as_posix()
        if rel.endswith(".css"):
            fautes += css(f)
        elif rel.endswith(".swift"):
            fautes += swift(f)
        elif rel.endswith(".html"):
            fautes += html(f)
    if fautes:
        print("règle « aucune bordure » non respectée :")
        for x in fautes:
            print("  " + x)
        print(f"\n{len(fautes)} entorse(s). Un plan se distingue par son FOND, pas par un trait "
              "(seuls :focus-visible, border-radius, une bordure transparente servant de forme, "
              "et un .stroke marqué EXEMPT: sont admis).")
        sys.exit(1)
    print(f"aucune bordure de surface : {len(cibles)} fichier(s) vérifiés ✓")


if __name__ == "__main__":
    main()
