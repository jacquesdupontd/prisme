# Journal des modifications

Tout changement notable. Le format suit [Keep a Changelog](https://keepachangelog.com/fr/1.0.0/),
le projet suit [SemVer](https://semver.org/lang/fr/).

## [1.0.0] — 2026

Le cœur du projet : enregistrer l'écran **avec l'audio de la sortie par défaut,
sans périphérique agrégé**, en pleine qualité, et relire/couper sur place.

### Ajouté

* **Capture macOS native** (`ScreenCaptureKit` + `AVAssetWriter` matériel) :
  fenêtre, bureau, tout l'écran ; audio du système via `capturesAudio`
  (zéro BlackHole, zéro agrégat) ; micro mixé en plus si activé.
* **Réglages** : Full HD 1080p · QHD 1440p · 4K 2160p · natif ; cible de débit
  (Éco → Max, curseur libre en Mb/s) ; 24/30/60 i/s ; curseur visible ou non.
* **Formats** : H.264 · MP4, HEVC · MOV, HEVC 10 bits, ProRes 422 HQ, ProRes 4444 —
  côté web, le conteneur est choisi selon ce que le navigateur sait encoder
  (VP9/AV1 · WebM, H.264/VP8 · MP4) et l'app le dit avant d'enregistrer.
* **Dossier de sortie** : navigateur libre, mémorisé ; côté web, écriture directe
  dans le dossier (File System Access) avec repli sur le téléchargement.
* **Aucune limite de durée** (Tap Record est bridé à 5 minutes) ; le disque est la
  seule contrainte, l'espace libre est affiché.
* **Lecteur + banc de montage** : bibliothèque avec vignettes, repères A/B,
  poignées, lecture A→B, **coupe ré-encodée**, export, image PNG, téléchargement,
  suppression.
* **Contrôles pendant l'enregistrement** : overlay dans la version web (chrono,
  poids, i/s, vumètre, Arrêter, réduction en pastille, ⌘/Ctrl+⇧+R) et
  **panneau flottant** dans l'app macOS — lui **non filmé**, le filtre de capture
  excluant les fenêtres du propre processus.
* **Interface** deux couleurs (encre/os + signal vermillon), fond bas-poly
  facetté, logo en SVG, monospace pour les chiffres.
* **Fichier de diagnostics** et panneau « Diagnostics » (permissions, macOS,
  encodeurs disponibles) pour aider à déboguer à distance.

### Corrigé

* Le sélecteur de source était un cul-de-sac : cliquer un type de source **ouvre
  maintenant** la fenêtre de partage, et le bouton porte le nom de ce qu'il va
  chercher ; lancer sans source cercle le panneau au lieu d'afficher une erreur.
* Bibliothèque vide sans issue : elle propose « Choisir une source ».
* Interface parfois non peinte après un rechargement (le navigateur ne composait
  plus les couches fixes) : `backdrop-filter` retirés, fond plafonné à 24 i/s et
  gelé pendant l'enregistrement, plus un **contrôle d'affichage qui recharge une
  fois** (garde anti-boucle) et avertit si ça persiste.
* Durée fausse sur les WebM lus par Chrome (`Infinity`) : durée réelle mesurée et
  réparée, bannière de montage et poignées cohérentes.
* Libellés de source non affichables (`#<a8e2c…>`) assainis ; résolution affichée
  celle du flux réel et non celle demandée ; puces de format qui se tronquaient.
* Audio : 48 kHz stéréo, mix micro + système, `excludesCurrentProcessAudio` pour
  ne pas s'entendre deux fois.

* **Compilation sur Apple Silicon (M1, Command Line Tools)** — le panneau flottant
  n'a plus de contour (règle du projet : aucune bordure pour délimiter une surface) ;
  les verrous passent de `NSLock` (non `Sendable`, son `lock()`/`unlock()` est une
  erreur en contexte async sous Swift 6) à `os_unfair_lock` via une petite classe
  `RawLock` à API synchrone ; `switch` sur `SCStreamOutputType` rendu exhaustif ;
  retrait d'un `??` inutile sur un `CGWindowID` non optionnel.
* **Installation sur un Mac en Command Line Tools seules** — quand le SDK le plus
  récent installé est plus récent que la chaîne de macros SwiftUI de la machine
  (`external macro implementation type 'SwiftUIMacros.StateMacro' could not be found`),
  `mac/build_dmg.sh` détecte l'échec et **relance avec le SDK macOS 26 le plus récent**
  trouvé sur le Mac ; s'il n'y en a aucun entre 13 et 26, le script le dit clairement
  (installer Xcode). Le choix du SDK est trié par version réelle (`26.10 > 26.5 > 26`).

## Notes

* Les Mb/s sont une **cible** : VideoToolbox et `MediaRecorder` font au mieux.
* Une source protégée (Netflix, certains appels) peut rendre l'image noire ou
  le son muet : ce n'est pas contournable, et ça ne sera pas.
* Le `.dmg` fourni par `mac/build_dmg.sh` est **signé ad hoc** : il s'installe sur
  **ta** machine. Pour une distribution publique, signe et notarise avec ton
  propre identifiant (voir `README.md`).
