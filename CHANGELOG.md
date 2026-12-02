# Journal des modifications

Tout changement notable. Le format suit [Keep a Changelog](https://keepachangelog.com/fr/1.0.0/),
le projet suit [SemVer](https://semver.org/lang/fr/).

## [1.0.3]

### Changé
* **La barre du bas, refaite** (page web et app macOS) : tous les libellés sur une même ligne,
  toutes les valeurs sur une même ligne de base, la durée en grand. Dans l'app, la jauge de
  niveau est centrée sur les chiffres et l'état passe à droite, dans la même grille.
  Le bouton a une largeur fixe et ne se tronque jamais : couleur os avec un point vermillon au repos,
  vermillon avec un carré d'arrêt blanc et un halo qui bat pendant l'enregistrement. Il
  rappelle son raccourci, ⇧⌘R.
* **Le panneau flottant pendant l'enregistrement** (app macOS) : le trait de séparation est retiré,
  une jauge de niveau est ajoutée sous le compteur d'images, et le bouton Arrêter porte son
  carré.

### Corrigé
* **La barre du bas se cachait encore en réduisant la fenêtre** (app macOS) : le dock est
  désormais posé en `safeAreaInset` sous les panneaux. Les panneaux rétrécissent et défilent,
  la barre reste entière à toutes les tailles, première ouverture comprise.
  La liste des sources défile d'un bloc avec son avertissement de permission.
* **Le choix de la source passait sous la barre** (page web, fenêtre basse) : la scène est
  bornée à la hauteur disponible au-dessus du dock, et un fondu sépare le contenu du dock.
* Barre web : plus de séparateurs ni de pastille « aucune limite de durée ». Sous 980 px,
  la mention disparaît. Au téléphone, le bouton prend toute la largeur au-dessus des quatre
  valeurs.

## [1.0.2]

### Changé
* **Un seul symbole partout** : l'icône d'app, le logo de la page web, la favicon, le logo
  de l'app macOS et son écran vide reprennent le même dessin, celui de l'écran vide : grand
  triangle en os avec sa facette éclairée, triangle intérieur en encre, et au centre le
  **voyant d'enregistrement** vermillon. Le rayon de la 1.0.1 disparaît. Tout est en aplats
  (un trait de 1 px disparaît à 16 px) ; le voyant fait ~12 % de la tuile et reste visible
  dans le Dock à 32 px. Dans la page, le symbole n'est défini qu'une fois (`<symbol>`).
* Puces de définition : `720p`, `1080p`, `natif`… au lieu des dimensions complètes.

### Corrigé
* **Barre du bas tronquée quand on réduit la fenêtre** (app macOS) : les réglages défilent
  désormais dans leur panneau, le dock garde sa hauteur naturelle (`fixedSize`), et la
  fenêtre ne descend plus sous la taille minimale de son contenu
  (`windowResizability(.contentSize)`, 900×560). Premier lancement en 1180×700.
* **En-tête sous les boutons de fenêtre** : avec la barre de titre masquée, les onglets
  passaient sous les feux tricolores ; ils sont décalés de 78 pt. « PRISME » ne se replie
  plus en « PRISM / E ».
* **Rastériseur de l'icône** (`tools/make_icon.py`) : un aplat d'opacité 1 n'était pas
  découpé par sa forme et couvrait toute la toile, coins compris. Le masque s'applique
  désormais à toutes les formes. Nouveau contrôle : le voyant vermillon doit être au centre,
  et nulle part ailleurs.

## [1.0.1]

### Ajouté
* **Icône d'app.** Source vectorielle `assets/prisme-icon.svg` (grille macOS : forme
  824×824 centrée dans un artboard 1024, rayon 185), maître `assets/prisme-icon-1024.png`,
  et `tools/make_icon.py` qui relit la source pour la régénérer à l'identique
  (`--preview`, `--planche` : rendus 128/64/32/16 px sur quatre fonds, sans agrandissement).
  `mac/build_dmg.sh` fabrique le `.icns` avec `sips` + `iconutil` (présents sur macOS
  sans Xcode), le place dans le bundle et **vérifie** que `CFBundleIconFile` pointe bien
  dessus. La favicon de la page web reprend le même dessin.
* **Contrôle `tools/check_borders.py`** : vérifie CSS, styles en ligne, CSS inliné du
  standalone et `.stroke` Swift. `tools/make_standalone.py` l'appelle avant d'écrire.

### Corrigé
* **Chemin du maître d'icône dans `mac/build_dmg.sh`** : `ROOT` est le dossier `mac/`, le maître
  est à la racine du dépôt. Le script échouait (« maître d'icône absent ») sur une machine
  réelle. Nouvelle variable `DEPOT` (racine du dépôt), `MAITRE="$DEPOT/assets/…"` ; le message
  d'erreur affiche le chemin cherché. Aucun autre chemin du script ne supposait la racine
  (`Package.swift`, `swift build`, `dist` visent bien `mac/`).
* **Composition du rastériseur** (`tools/make_icon.py`) : les calques étaient posés avec
  `Image.paste`, qui **remplace** les pixels sous un masque opaque au lieu de composer. La tuile
  d'encre était donc peinte puis effacée par le halo et par le liseré de lumière (alpha 21
  mesuré dans le maître). Passage à `Image.alpha_composite` (source-over).
* **Contrôles de l'icône** : cinq points de la tuile où ne passe aucun motif doivent être
  opaques, quatre coins (dont deux dans le carré mais hors du coin arrondi) transparents.
  Ils tournent à **chaque** fabrication, plus une empreinte sha256 consignée dans
  `assets/prisme-icon.sha256` : un rastériseur qui change de comportement échoue au lieu de
  publier silencieusement une icône sans forme.

### Changé
* **Plus aucune bordure** (règle du projet : un plan se distingue par son **fond**,
  jamais par un trait). Panneaux, titres, puces de réglage (définition, débit, images/s,
  format), sélecteur Fenêtre/Bureau/Tout l'écran, cases du dock, étiquette ILIMITÉ,
  touche `kbd`, overlay d'enregistrement, pastille, cartes, timeline, boutons : tout passe
  sur des niveaux de fond ; un choix se montre par une teinte vermillon. Idem côté app
  macOS (puces, interrupteur, boutons, surfaces).
* **Anneau de focus clavier** ajouté (`:focus-visible`) : sans les bordures, la navigation
  au clavier doit rester visible. C'est le seul trait conservé, avec les bordures
  `transparent` qui servent de forme (flèche de la tête de lecture) et le tracé du logo
  et du fond facetté, qui sont des dessins.
* Version par défaut du script de construction : **1.0.1**.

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
