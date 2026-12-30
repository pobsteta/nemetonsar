# nemetonsar 2026.12.3

* `nemetonsar_run()` peut garder les images Sentinel-1 d'un calcul à l'autre (`dossier_images`,
  `limite_images_mo`) : seules les images absentes sont relues, la carte est la même au bit près.
  Sans `dossier_images`, rien ne change (ADR 0005).
* `nemetonsar_images()` dit, avant un calcul, combien d'images manquent et la place du dossier.
* Un calcul sur plusieurs bandes ne peut plus se figer quand une seule image reste à lire : avec
  `flux > 1`, les images ne sont lues que par des processus enfants.
* `s1_rechercher()` rend aussi la date de traitement de chaque image (`traitement`)
  et la somme de contrôle de son fichier au catalogue (`somme`).
* Versions : `DESCRIPTION` est la seule source ; la CI n'écrit plus le numéro et une fusion ne publie
  que si la version est stable (`AAAA.M.N`).

# nemetonsar 2026.12.2

Versions publiées jusqu'ici : voir les notes des releases GitHub.

* Les tags jusqu'à v2026.12.2 portent dans `DESCRIPTION` le numéro précédent (v2026.12.2 porte 2026.12.1).
