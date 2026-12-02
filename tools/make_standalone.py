#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Régénère standalone.html — le même PRISME web, en un seul fichier.

    python3 tools/make_standalone.py

`index.html` reste la source de vérité. `standalone.html` n'est que du copié-collé
automatique : CSS et JS inlinés, aucune balise externe, donc il s'ouvre par un
double-clic (file://) sans serveur, depuis une clé USB, n'importe où.

Le script ÉCHOUE si une balise externe survit ou si un fichier manque : pas de
version périmée qui traîne dans le dépôt.
"""
import pathlib
import re
import sys

root = pathlib.Path(__file__).resolve().parent.parent
JS = ("lowpoly.js", "recorder.js", "editor.js")

html = (root / "index.html").read_text(encoding="utf-8")
css = (root / "app.css").read_text(encoding="utf-8")

parts = []
for name in JS:
    src = (root / name).read_text(encoding="utf-8")
    # "</script>" dans une chaîne tuerait le bloc inline : on le neutralise.
    src = src.replace("</" + "script>", "<\\/" + "script>")
    parts.append("/* ═════════════════ %s ═════════════════ */\n%s" % (name, src))
js = "\n".join(parts)

out = html.replace(
    '<link rel="stylesheet" href="app.css">',
    "<style>\n%s\n</style>" % css,
)
out = re.sub(
    r"<script src=\"lowpoly\.js\"></script>\s*\n"
    r"<script src=\"recorder\.js\"></script>\s*\n"
    r"<script src=\"editor\.js\"></script>",
    "<script>\n%s\n</script>" % js.replace("\\", "\\\\"),
    out,
)

# ── garde-fous ──────────────────────────────────────────────────────────────
left = [u for u in re.findall(r'(?:<script src|href)="([^"]+)"', out)
        if not u.startswith(("http", "data:", "#", "mailto"))]
if left:
    sys.exit("ABANDON : balises externes restantes → %s" % left)
for name in JS + ("app.css",):
    if ("═ %s ═" % name) not in out and name not in ("app.css",):
        sys.exit("ABANDON : %s absent du fichier produit" % name)
for marker in ("id=\"rov\"", "id=\"rpill\"", "class=\"cells\"", "id=\"libGo\""):
    if marker in html and marker not in out:
        sys.exit("ABANDON : %s perdu dans la version mono-fichier" % marker)

(root / "standalone.html").write_text(out, encoding="utf-8")

# règle du projet : aucune bordure pour délimiter une surface — contrôlée ici aussi,
# car un standalone régénéré de travers publierait des traits pourtant retirés du CSS.
import subprocess
r = subprocess.run([sys.executable, str(root / "tools" / "check_borders.py"),
                    str(root / "standalone.html")], capture_output=True, text=True)
if r.returncode != 0:
    sys.exit("ABANDON : version mono-fichier non conforme à la règle « aucune bordure »\n" + r.stdout)
n = len(out.encode("utf-8"))
print("standalone.html écrit — %.0f Ko, %d lignes, aucune dépendance externe"
      % (n / 1024, out.count("\n") + 1))
