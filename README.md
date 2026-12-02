# PRISME

<img src="assets/prisme-icon-1024.png" alt="Icône de PRISME" width="72" height="72" align="left" hspace="14">

Enregistreur d'écran pour Apple Silicon, macOS 13 et plus : **l'image et le son du
système, sans rien installer d'autre**. Pas de périphérique audio agrégé, pas de
pilote de son, aucune limite de durée — seul l'espace libre sur ton disque compte.

Deux façons de l'utiliser, une seule interface :

* **L'app macOS** (`mac/`) — capture native via ScreenCaptureKit : une fenêtre, un
  bureau ou tout l'écran, **avec le son de la sortie audio par défaut** (casque
  compris), en H.264, HEVC ou ProRes, jusqu'à la 4K et 160 Mb/s.
* **La page web** (`index.html`, ou `standalone.html` qui s'ouvre par un double-clic) —
  mêmes réglages dans Chrome. Idéal pour essayer tout de suite : le navigateur ne
  transmet que le son de l'onglet partagé, pas celui de tout l'écran. Pour le son
  du système, c'est l'app macOS qu'il te faut.

Les deux savent choisir la source, la définition (Full HD, QHD, 4K ou native), le
débit cible en Mb/s, les images/s et le format — puis relire, couper et exporter un
clip sans quitter l'application.

---

## Installer l'app macOS — 2 minutes

Il te faut Xcode ou les Command Line Tools (`xcode-select --install`).

```bash
bash mac/build_dmg.sh
```

Le script compile, emballe `Prisme.app`, signe, construit **`mac/dist/Prisme.dmg`**, et se vérifie à
chaque étape (bundle, exécutable, architecture, signature, DMG remonté). Aucun compte développeur,
aucun entitlement, aucune sandbox.

Ensuite :

1. Ouvre le DMG, **glisse Prisme dans Applications**.
2. Ouvre Prisme. Si macOS refuse :
   * **macOS 15 Sequoia** : *Réglages Système → Confidentialité et sécurité* → bouton **« Ouvrir quand même »**, puis relance.
     (Le clic droit → Ouvrir ne suffit plus depuis Sequoia.)
   * copie construite par toi-même : `xattr -dr com.apple.quarantine /Applications/Prisme.app`
3. Accepte **« Enregistrement de l'écran »**. Prisme se relance seul.

Sans Xcode, en développement : `cd mac && swift run`.

### « external macro implementation type 'SwiftUIMacros.StateMacro' could not be found »

Cas **mesuré** (MacBook Pro M1, Command Line Tools seules, SDK par défaut = macOS 27) : le SDK
le plus récent installé est plus récent que la chaîne de macros SwiftUI de la machine, et `@State`
ne compile plus. `mac/build_dmg.sh` **le détecte tout seul et relance** avec le SDK macOS 26 le
plus récent trouvé sur le Mac (chez nous : `MacOSX26.5.sdk`). S'il n'y a **aucun** SDK macOS
13 → 26, le script le dit : installe Xcode, ou récupère un SDK 26 via les Command Line Tools.

Pour tester à la main :

```bash
cd mac && SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift build -c release
```

La cible reste macOS 13.0+ (`Package.swift`) : le SDK sert à compiler, pas à restreindre
l'app livrée. Le projet est testé avec un SDK 26 — c'est la valeur sûre en Command Line Tools.

### Si la permission reste bloquée

Une recompilation signée *ad hoc* change l'identité du binaire : l'ancienne autorisation peut rester
cochée sans être effective. Relance **l'exemplaire installé** (`/Applications/Prisme.app`), et si besoin :

```bash
tccutil reset ScreenCapture com.prisme.recorder
```

L'onglet **diagnostics** de l'app affiche en direct : état de la permission, nombre d'écrans/fenêtres,
**images écrites**, **buffers audio** et **crête audio**. Images à 0 + permission cochée = permission morte.
Images qui montent + crête à 0 = scène silencieuse, pas une panne.

Signature plus stable d'un Mac à l'autre (facultatif) : crée un certificat *auto-signé* dans Trousseaux
d'accès (« Prisme Local Signing ») puis

```bash
SIGN_IDENTITY="Prisme Local Signing" bash mac/build_dmg.sh
```

---

## Réglages

| | |
|---|---|
| **Source** | une fenêtre précise · un bureau (multi-écran) · tout l'écran |
| **Définition** | Full HD · QHD · 4K UHD · natif (résolution réelle, jamais agrandie) |
| **Débit** | curseur **2 → 160 Mb/s**, estimation Mo/min en direct |
| **Codec** | H.264 (.mp4) · HEVC (.mp4) · ProRes 422 (.mov), accéléré par le moteur média |
| **Images/s** | 24 · 30 · 60 · 120 |
| **Audio** | sortie par défaut (ScreenCaptureKit) · micro (macOS 15) · curseur visible |
| **Dossier** | à toi de choisir, mémorisé |

L'enregistrement s'arrête à la main : **aucune durée maximale**.

## Contrôles pendant l'enregistrement

* **app macOS** — un **panneau flottant** par-dessus tout (chrono, images écrites,
  bouton **Arrêter**, `⌘⇧R`). Il appartient au processus de Prisme, or le filtre de
  capture exclut les fenêtres de ce processus : **le panneau n'apparaît pas dans la
  vidéo**. C'est la bonne réponse à « comment j'arrête sans chercher la fenêtre ? ».
* **app web** — le navigateur ne peut pas rester au-dessus des autres fenêtres :
  l'overlay est **dans la page** (chrono, poids, i/s, vumètre, **Arrêter**, Masquer,
  `⌘/Ctrl+⇧+R`) et se réduit en pastille. Sur une capture d'écran entière, il sera
  visible dans la vidéo — utilise l'app macOS pour l'overlay non filmé.

## Banc de montage

Bibliothèque du dossier choisi, vignette et durée lues sur le fichier, lecture (QuickTime ou dans l'app),
repères **A/B**, **export de la coupe** à côté de l'original.

## App web

`index.html` dans Chrome : enregistrement réel (VP9 / AV1 / VP8 / H.264-MKV), débit en Mb/s, bibliothèque
persistante (IndexedDB), dossier de sortie via le sélecteur de dossiers, banc de montage avec coupe
ré-encodée. Raccourcis : `R` enregistrer · `⌘/Ctrl+⇧+R` arrêt · `1 2 3` onglets · `espace` lecture ·
`I` / `O` repères · `[` `]` image par image.

## Le dépôt

L'icône a sa source vectorielle et son outillage : `assets/prisme-icon.svg` (grille
macOS, deux couleurs, aucune bordure), `assets/prisme-icon-1024.png` le maître dont
`mac/build_dmg.sh` tire le `.icns` avec `sips` et `iconutil`, et `tools/make_icon.py`
pour tout refaire :

```bash
python3 tools/make_icon.py --planche   # maître + planche réelle 128/64/32/16 px, fonds clair et sombre
```

La fabrication est **contrôlée** : cinq points de la tuile où ne passe aucun motif doivent être
opaques, quatre coins transparents, et une empreinte (`assets/prisme-icon.sha256`) empêche
une dérive silencieuse du rastériseur — relance le script, il doit te rendre exactement le
même fichier.

La règle « aucune bordure pour délimiter une surface » est tenue par
`python3 tools/check_borders.py` — appelé à chaque génération de la version
mono-fichier, donc un trait ne peut pas revenir en silence.


```
index.html app.css recorder.js editor.js lowpoly.js   interface + moteur web
mac/Package.swift  mac/build_dmg.sh                   bundle + DMG auto-vérifié
mac/Sources/Prisme/Engine.swift                        ScreenCaptureKit → AVAssetWriter
mac/Sources/Prisme/PrismeApp.swift                     état, dossier, coupe
mac/Sources/Prisme/Interface.swift                     même signature visuelle, facettes comprises
mac/Sources/Prisme/Controls.swift                      panneau flottant (non filmé)
CONTRIBUTING.md  CHANGELOG.md  SECURITY.md  LICENSE    pour les humains
```

**Cloner et construire**

```bash
git clone https://github.com/jacquesdupontd/prisme.git
cd prisme/mac && bash build_dmg.sh        # → mac/dist/Prisme.dmg
```

* **Version mono-fichier** — `standalone.html` : le même PRISME web, CSS et JS
  inlinés, zéro dépendance externe ; il s'ouvre par un double-clic, sans serveur
  (clé USB, avion, poste voisin). Régénère-le après toute modification du web avec
  `python3 tools/make_standalone.py` — le script **échoue** si une balise externe
  survit ou si une pièce manque : pas de version périmée qui traîne. `index.html`
  reste la source de vérité.
* **Rôle de chaque fichier, règle des deux couleurs** → `CONTRIBUTING.md`.
* **Historique des versions** → `CHANGELOG.md`.
* **Faille de sécurité** → `SECURITY.md` (signalement privé, jamais en issue publique).
* **Bogue** → [ouvrir une issue](https://github.com/jacquesdupontd/prisme/issues/new?template=bug_report.md)
  en joignant le rapport de l'onglet Diagnostics.

## Distribuer une version publique (facultatif)

`mac/build_dmg.sh` produit un DMG signé *ad hoc*, pour **ta** machine. Pour que
n'importe qui l'installe sans la mise en garde de Gatekeeper :

1. Un compte Apple Developer (99 $/an) — c'est le seul vrai coût de la distribution.
2. Dans `mac/`, ajoute un fichier `Entitlements.entitlements` vide (la non-sandbox suffit)
   et signe avec ton identité :
   ```bash
   SIGN_IDENTITY="Developer ID Application: Ton Nom (TEAMID)" bash mac/build_dmg.sh
   xcrun notarytool submit mac/dist/Prisme.dmg --apple-id toi@ex.com --team-id TEAMID --password app-psswd --wait
   xcrun stapler staple mac/dist/Prisme.dmg
   ```
3. Publie le `.dmg` dans **GitHub Releases** (glisser-déposer le fichier). C'est ce lien
   que tu mets en avant sur la page du dépôt.

## Licence

Libre et gratuit sous [MIT](LICENSE) — utilise, modifie, redistribue, garde la mention de licence.

```
index.html app.css recorder.js editor.js lowpoly.js   interface + moteur web
mac/Package.swift  mac/build_dmg.sh                   bundle + DMG auto-vérifié
mac/Sources/Prisme/Engine.swift                       ScreenCaptureKit → AVAssetWriter
mac/Sources/Prisme/PrismeApp.swift                    état, dossier, coupe
mac/Sources/Prisme/Interface.swift                    même signature visuelle, facettes comprises
```
