# Sécurité

PRISME enregistre l'écran : ce qu'il écrit est potentiellement très sensible.
Traite le projet avec les précautions d'usage.

## Ce que fait l'application

* Elle n'appelle **aucun réseau**. Pas de télémétrie, pas de mise à jour à
  distance, pas de compte.
* Elle utilise les droits système **Capture d'écran** et **Micro** (macOS),
  demandés au premier usage et réversibles dans Réglages système →
  Confidentialité et sécurité.
* Côté web, tout reste dans le navigateur : les clips sont stockés en
  `IndexedDB` (ton disque, ton navigateur) ou écrits dans le dossier que tu
  choisis. Rien ne quitte la machine.

## Signaler une faille

Utilise le **signalement privé de GitHub** : onglet **Security** de ce dépôt →
*Report a vulnerability*. Le message n'est visible que par les mainteneurs, et la
discussion peut ensuite être rendue publique une fois le correctif publié.

Merci de ne pas ouvrir d'issue publique pour un problème de sécurité : elle reste
lisible par tout le monde avant qu'un correctif existe.

Réponse visée sous 7 jours.

## Limites assumées

* Un enregistrement **ne doit contenir que ce que tu as le droit de capter**.
  Le contournement de sources protégées (DRM) n'est pas prévu et n'est pas
  acceptable : une capture d'écran d'un flux protégé peut rendre l'image noire
  ou le son muet, c'est le comportement attendu du système.
* Le `.dmg` produit par `mac/build_dmg.sh` est signé **ad hoc** : réservé à ta
  machine. Pour distribuer, signe avec ton identifiant Apple Developer et
  notarise (voir `README.md`). Une app non notarisée déclenche la mise en
  garde de Gatekeeper — c'est une protection, pas un bug.
* L'audio système capté suit la **sortie par défaut** au moment de
  l'enregistrement : change de périphérique en cours de route et l'audio suit le
  changement (macOS 13+ ne permet pas toujours de basculer en direct ; dans ce
  cas, relance l'enregistrement).
