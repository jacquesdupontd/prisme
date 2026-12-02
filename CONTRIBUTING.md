# Contribuer à PRISME

Merci ! PRISME est petit volontairement : une interface, un moteur, aucune
dépendance externe. Voici l'essentiel pour être efficace vite.

## Deux couches, un seul design

| Couche | Fichiers | Rôle |
| --- | --- | --- |
| **Web** (démo, zéro install) | `index.html`, `app.css`, `recorder.js`, `editor.js`, `lowpoly.js` | Enregistrement via `getDisplayMedia` + `MediaRecorder`, lecteur, coupe A/B, bibliothèque `IndexedDB`. |
| **macOS** (l'app réelle) | `mac/Sources/Prisme/*.swift` | `ScreenCaptureKit` + `AVAssetWriter` (matériel), audio système natif, panneau flottant, `build_dmg.sh`. |

L'app native est **la** version recommandée : le web tourne dans Chrome et hérite
de ses limites (pas d'audio système sur Windows/Firefox, codecs selon la version).

## Construire

```bash
# App macOS + .dmg local (unsigned, pour ta machine)
cd mac && ./build_dmg.sh          # → dist/Prisme-<date>.dmg

# Vite, sans DMG
cd mac && swift run Prisme

# Web
ouvre index.html dans Chrome
```

Il faut macOS 13+ et `xcode-select --install`.

## Deux couleurs, vraiment deux

`ink #080C0E` · `bone #EDE6D9` · `sig #E0512F` (uniquement les signes vitaux :
record, niveau audio, sélection). Les nuances ne sont que l'encre et l'os
translucides. **Pas de dégradé d'arc-en-ciel, pas de glassmorphism, pas de
troisième couleur.** Toute contribution visuelle garde cette règle.

Typo : une serif (titres) + une monospace (chiffres). Le logo est le prisme
triangle en SVG, pas une image.

## Ajouter un réglage

1. `Settings` (`mac/Sources/Prisme/Engine.swift`) → le champ + la valeur.
2. Les puces dans `Interface.swift` (`grp` « Réglages »).
3. Côté web : `S` / `buildFmt()` dans `recorder.js` + les `.chip` dans `index.html`.

Les Mb/s ne sont qu'une **cible** : l'encodeur matériel fait ce qu'il peut
(c'est vrai aussi bien pour VideoToolbox que pour `MediaRecorder`).

## Ce qui est non négociable

* **Jamais de périphérique audio agrégé** : l'audio système passe par
  `SCStreamConfiguration.capturesAudio`. C'est la raison d'être du projet.
* **Ne pas se filmer soi-même** : le `SCContentFilter` exclut les fenêtres du
  propre processus (cf. `Engine.start`, cas `.display`). Le panneau flottant en
  dépend.
* Les entrées de l'`AVAssetWriter` sont ajoutées **avant** `startWriting()`, et
  `startSession` est appelé sur le **premier PTS vidéo** (une seule origine
  temporelle). Ne casse pas ça.

## Vérifier avant d'ouvrir une PR

* Web : `index.html` dans Chrome, Console propre (aucune erreur), enregistre 5 s,
  ouvre le clip, coupe-le, recharge la page.
* macOS : `swift build -c release` passe ; enregistre une fenêtre puis un écran ;
  vérifie que le panneau flottant **n'apparaît pas** dans la vidéo ; vérifie
  l'audio système (`capturesAudio`) et l'audio de l'app (`desktopIndependentWindow`).

## Dépannage connu

* **Écran noir / pas de source** → Réglages système → Confidentialité →
  Capture d'écran : coche Prisme, puis relance l'app (macOS ne redonne pas le
  droit à chaud).
* **Silence alors que « Sortie audio par défaut » est activé** → source
  protégée (Netflix, certains appels) ou casque en entrée ; le webmute de
  Chrome coupe aussi l'audio, vérifie que l'onglet n'est pas réduit en silencieux.
* **Un seul rechargement ne suffit pas (web)** → le navigateur n'a pas peint les
  couches fixes ; le contrôle d'affichage de `recorder.js` recharge une fois et
  affiche un message si ça persiste.

Les PR qui ajoutent une dépendance (npm, SPM) seront refusées : garde-le petit.
