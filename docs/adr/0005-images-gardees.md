# ADR 0005 — Images Sentinel-1 gardées à la demande de l'appelant

- **Date :** 2026-12-30
- **Statut :** décidée (mission 414, validée par Pascal le 2026-12-30)
- **Remplace :** la règle du 2026-11-22 « les images ne sont pas gardées d'une exécution à l'autre », qui reste le **défaut**

## Décision

`nemetonsar_run()` garde les images Sentinel-1 lues seulement si l'appelant
donne `dossier_images`. Le calcul suivant ne lit que les images absentes et
rend la même carte au bit près, parce qu'il repart du fichier même que
`s1_lire()` avait écrit.

## Forme du dossier

```
<dossier_images>/ATTRIBUTION.txt
<dossier_images>/<mgrs>/x<xmin>_y<ymax>_<ncol>x<nrow>/s1_<serie>/<AAAA-MM-JJ>.tif
                                                            .../<AAAA-MM-JJ>.cle
```

Un fichier par orbite, date et grille de lecture (bande de la tuile). La fiche
`.cle` porte la somme MD5 de l'image et ce qui doit être identique pour la
reprendre : grille, méthode de lecture, versions de terra, GDAL et PROJ,
tranches, et pour chacune la date de traitement, la somme de contrôle et le
chemin du fichier source au catalogue (au 2026-12-30, sur 1 000 items
interrogés dans les Landes, 132 ont une date de traitement et tous une somme de
contrôle : ce sont la somme et le chemin qui signalent une republication).
Ni hôte ni jeton. Écriture sous un nom provisoire puis renommage, l'image avant la fiche.

## Choix prudents (délégation de Pascal du 2026-11-18)

- Limite `limite_images_mo` : 2000 Mo par défaut (une forêt de quelques km²
  prend quelques centaines de Mo). Au-delà, les images suivantes ne sont pas gardées.
- Un changement de version de terra, GDAL ou PROJ fait relire : un
  téléchargement de trop vaut mieux qu'une carte différente.
- nemetonsar n'efface rien d'une ancienne emprise : `nemetonsar_images()` rend
  ces dossiers (`autres`), l'appelant décide.
- La limite ne regarde pas la place libre : en garder. Pas de verrou entre deux
  calculs sur le même dossier.
- Avec `flux > 1`, les images ne sont lues que par des processus enfants.
- Des items sans identifiant ni date de traitement ne sont ni repris ni gardés.
