# Dater la bonne année sur une série de plusieurs années : mission 427

Script : [`dates-pluriannuelles.R`](dates-pluriannuelles.R). Séries **simulées** ; aucune donnée
réelle dans ce rapport. Tous les paramètres de la simulation sont **provisoires, non sourcés**.

**Problème.** La règle `"premiere_sous_seuil"` prend la première date où une orbite passe sous
−3,45 dB. Sur une longue série, un creux passager (gel, sol sec) arrive avant la coupe.

## Simulation

Coupe à date connue (baisse de 3,5 à 6 dB, repousse 0,25 dB/an), 2 à 4 orbites à 12 jours,
speckle 1,1 dB après filtre, bruit commun par date 0,6 dB, 1,5 creux passager par an (5 à
30 jours, 1 à 4 dB). 2, 4 et 8 années analysées. Variantes défavorables : repousse 1,2 dB/an ;
deux sécheresses de 3 à 6 mois ; baisse faible (2,8 à 4 dB) et bruit 1,5 dB ; les trois réunies.
Détection commune à toutes les règles (minimum du ratio de détection ≤ −3,45 dB).

## Résultats

Pixels datés la bonne année (%), par nombre d'années :

| Règle | base 2 / 4 / 8 | sécheresses 2 / 4 / 8 | tout 2 / 4 / 8 |
|---|---|---|---|
| `premiere_sous_seuil` (ancien défaut) | 89 / 65 / 56 | 82 / 62 / 50 | 55 / 32 / 28 |
| `minimum` | 96 / 86 / 78 | 93 / 78 / 74 | 76 / 58 / 47 |
| Première sous le seuil qui tient (30 images) | 92 / 90 / 87 | 91 / 80 / 79 | 67 / 50 / 47 |
| Première sous le seuil près du minimum de détection | 93 / 77 / 69 | 85 / 65 / 62 | 72 / 56 / 48 |
| Marche ajustée sur toute la série | 100 / 99 / 98 | 99 / 91 / 98 | 84 / 85 / 71 |
| **`rupture` (fenêtres de 30 images)** | 100 / 99 / 98 | 99 / 89 / 99 | 88 / 88 / 87 |

Objets dans la bonne année (%, année la plus représentée puis médiane) :

| Règle | base 2 / 4 / 8 | tout 2 / 4 / 8 |
|---|---|---|
| `premiere_sous_seuil` | 91 / 73 / 64 | 58 / 24 / 31 |
| **`rupture`** | 100 / 100 / 100 | 91 / 98 / 96 |

L'écart croît avec la longueur de la série : l'hypothèse de la mission tient en simulation. Le
nombre d'orbites joue moins que la longueur.

## Choix

**`rupture`** : par orbite, minimum du ratio entre la moyenne des images des
`jours_rupture = 365` jours suivant la date et celle des 365 jours précédents (au moins `xa`
images de chaque côté) ; l'orbite au ratio le plus bas donne la date. Aucun seuil. Les tableaux
ci-dessus ont été mesurés avec une fenêtre de 30 images, abandonnée : au pas de 6 jours
(Sentinel-1C et 1D), 30 images ne couvrent que six mois, et la saison fait une fausse baisse à la
fin de la série. La marche ajustée faisait aussi bien sur la base, moins bien quand tout est
réuni. Le calcul par année n'a pas été essayé : il demande de recouper la détection, que la
mission garde inchangée.

La détection, `ratio.tif` et les réglages de détection ne changent pas. La **carte finale** peut
changer : les objets gardés dépendent de leur date (période demandée, passe 2019), et le masque
des pixels datés de 2019 retirés de la forêt aussi. `regle_date = "premiere_sous_seuil"` et
`date_objet = "mediane"` redonnent l'ancien calcul.

## Fenêtre en jours : saison, pas de 6 jours, deux passes

Mesuré avec `rcr_compute()` du paquet ; saison de ±1 dB, 6 jours sur les six derniers mois, deux
passes : la moitié de la baisse, puis le reste 270 jours après. 2 et 3 orbites. Pour chaque case :
2 / 4 / 8 années.

| Cas | Pixels, bonne année : ancienne règle | `rupture` | Objets, bonne année : ancienne | `rupture` |
|---|---|---|---|---|
| base | 93 / 84 / 48 | 100 / 97 / 99 | 100 / 92 / 54 | 100 / 100 / 100 |
| saison | 85 / 75 / 58 | 99 / 97 / 98 | 92 / 79 / 67 | 100 / 96 / 100 |
| saison et 6 jours | 83 / 71 / 54 | 95 / 100 / 100 | 79 / 83 / 62 | 96 / 100 / 100 |
| deux passes (saison, 6 jours) | 80 / 49 / 37 | 81 / 62 / 60 | 92 / 54 / 46 | 83 / 58 / 71 |

## Limites

- **Coupe en deux passes** : sous `rupture`, les pixels datés à 60 jours près de la première
  passe sont 51 / 28 / 23 %, de la seconde 29 / 46 / 38 %. La coupe est souvent datée de la seconde.
- **Fin de série** : près de la fin, le côté « après » est court et ne couvre pas toutes les
  saisons ; des dates y restent attirées, même avec la fenêtre en jours.
- **`date_peu_sure = FALSE` ne garantit pas la date** : des pixels peuvent se tromper ensemble.

## Date peu sûre

`part_date_proche` : part des pixels datés de l'objet à 365 jours au plus de `date_mediane`. Sur
les cas ci-dessus sous `rupture`, 90 % des objets à plus de 0,8 sont datés à ±182 jours (287
objets) : une part haute laisse un objet sur dix faux. Les classes basses sont presque vides. Le
seuil `part_date_sure = 0.8` est **provisoire, non sourcé**.
