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

**`rupture`** : par orbite, minimum du ratio entre la moyenne des `xb_rupture = 30` images
suivantes et celle des 30 précédentes ; l'orbite au ratio le plus bas donne la date. Aucun
seuil. La marche ajustée fait aussi bien sur la base, moins bien quand tout est réuni. Le
calcul par année n'a pas été essayé : il demande de recouper la détection, que la mission
garde inchangée. Limite : avec une baisse faible et une série courte, `rupture` date moins
bien à 60 jours près (64 %) que la marche (73 %).

La détection, `ratio.tif` et les réglages de détection ne changent pas. La **carte finale**
peut changer : les objets gardés dépendent de leur date (période demandée, passe 2019).
`regle_date = "premiere_sous_seuil"` et `date_objet = "mediane"` redonnent l'ancien calcul.

## Date peu sûre

`part_date_proche` : part des pixels datés de l'objet à 365 jours au plus de `date_mediane`.
Sous `rupture`, les objets à plus de 0,8 sont datés à ±182 jours dans 100 % des cas simulés
(661 objets), ceux de 0,66 à 0,8 dans 100 % (7), ceux de 0,5 à 0,66 dans 43 % (7). Le seuil
`part_date_sure = 0.8` est **provisoire, non sourcé** : les classes basses sont trop petites
pour le fixer. Une part haute ne prouve pas la date : des pixels peuvent se tromper ensemble.
