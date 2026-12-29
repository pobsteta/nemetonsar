# nemetonsar

[![CI](https://github.com/pobsteta/nemetonsar/actions/workflows/ci.yml/badge.svg)](https://github.com/pobsteta/nemetonsar/actions/workflows/ci.yml)
[![Release](https://github.com/pobsteta/nemetonsar/actions/workflows/release.yml/badge.svg)](https://github.com/pobsteta/nemetonsar/actions/workflows/release.yml)
[![Version](https://img.shields.io/github/v/release/pobsteta/nemetonsar?label=version)](https://github.com/pobsteta/nemetonsar/releases)
![Couverture](.github/badges/couverture.svg)
![R](https://img.shields.io/badge/R-%E2%89%A5%204.1-276DC3?logo=r&logoColor=white)
![terra](https://img.shields.io/badge/rasters-terra%20%C2%B7%20GDAL-4C8C2B)
![Sentinel-1](https://img.shields.io/badge/donn%C3%A9es-Sentinel--1%20RTC%20%C2%B7%20Planetary%20Computer-0078D4)
[![Méthode](https://img.shields.io/badge/m%C3%A9thode-SUFOSAT-2e7d32)](https://doi.org/10.1109/JSTARS.2024.3429012)
[![Méthode de l'Impératrice](https://img.shields.io/badge/pilotage-m%C3%A9thode%20de%20l%27Imp%C3%A9ratrice-8e44ad)](pilotage/kanban.md)
![Cycle de vie](https://img.shields.io/badge/cycle%20de%20vie-exp%C3%A9rimental-orange)
[![Licence](https://img.shields.io/badge/licence-GPL--3.0-blue)](LICENSE.md)

Package R de la famille [nemeton](https://github.com/pobsteta/nemeton) pour recalculer, sur une zone d'intérêt donnée, les cartes de coupes rases selon la méthode SUFOSAT (radar Sentinel-1).

La chaîne est complète, de l'AOI aux sorties en Lambert-93, avec une commande unique, `nemetonsar_run()`. Ses réglages restent provisoires jusqu'à la comparaison à la carte publiée v3.0.1 (mission 017). Voir le [brief projet](docs/brief.md) et le [kanban](pilotage/kanban.md).

## Installation

```r
# install.packages("remotes")
remotes::install_github("pobsteta/nemetonsar")
```

Chaque [release](https://github.com/pobsteta/nemetonsar/releases) fournit aussi l'archive `nemetonsar_AAAA.M.N.tar.gz`, installable avec `install.packages("<archive>", repos = NULL)`.

## À savoir avant de lire la carte

- **Période** : la carte commence en 2019 ; 2018 est hors périmètre.
- **À partir du 2026-06-30** (bascule Sentinel-1A vers 1C/1D) : le calage du seuil vient de Sentinel-1A ; depuis la bascule, davantage de forêts intactes passent sous le seuil ; l'effet varie selon l'orbite et le mois. Ces détections se confirment avec une autre source, par exemple Sentinel-2. `nemetonsar_run()` avertit et le dit dans `res$bascule_s1`.
- **Postes BD Forêt FF0 et FO0** (« sans couvert arboré » au relevé, comptés comme forêt) : un événement daté n'y est pas forcément une coupe d'arbres.

## Exemple

```r
library(nemetonsar)

date_vers_yyddd(as.Date("2024-03-15"))
#> [1] 24075
yyddd_vers_date(24075L)
#> [1] "2024-03-15"
```

## Développement

- **Jamais de push direct sur `main`** : tout passe par une pull request.
- **Pas de code sans tests** : `devtools::test()` en local ; la CI lance `R CMD check`, tests compris, sur chaque pull request et chaque push de `main`.
- La CI mesure la couverture avec `covr` et met à jour le badge sur `main`.

## Versions et releases

Règle, celle de nemeton, valable à partir de la prochaine version (les tags jusqu'à v2026.12.2 portent dans `DESCRIPTION` le numéro précédent) :

- Numéro **`AAAA.M.N`** : mois sans zéro ; `N` repart à 1 chaque mois (dernier tag du mois + 1).
- **Une seule source** : le champ `Version` de `DESCRIPTION`. La version du commit tagué est celle du tag ; la CI ne l'écrit jamais.
- Entre deux versions : `AAAA.M.N.9000`, `N` étant la dernière version publiée ; jamais `.9001`. **Une fusion ne publie alors rien.**
- **Publier** : fusionner une PR qui pose la version stable dans `DESCRIPTION` et l'entrée `# nemetonsar AAAA.M.N` en tête de `NEWS.md` (la CI échoue si elles diffèrent).
- Après une CI verte sur `main`, le workflow `Release` construit l'archive, pose le tag annoté et crée la release, une seule fois. La PR suivante repasse en `.9000`.

La décision est prise par `.github/scripts/version-stable.sh`, testé par `test-version-stable.sh`.

### Notation des commits et des pull requests

Comme dans marculus, le **titre de chaque pull request est un commit conventionnel**, en français, qui cite la mission quand il y en a une. La pull request est fusionnée **en squash** : son titre devient le message du commit sur `main`, suivi de son numéro.

| Préfixe | Pour | Exemple |
|---|---|---|
| `feat:` | une fonction nouvelle du package | `feat: compare_reference(), comparaison à la carte publiée (mission 017) (#12)` |
| `fix:` | une correction du package | `fix: lecture parallèle sans blocage sous GDAL 3.11 (mission 023) (#13)` |
| `perf:` | un gain de temps, à résultats identiques | `perf: orbites en parallèle (mission 021) (#10)` |
| `docs:` | la documentation, le README, une analyse | `docs: rapport de la tuile pilote des Landes (#14)` |
| `docs(pilotage):` | le pilotage : kanban, journal, fiches, cycles | `docs(pilotage): cycle 10 clos, mission 023 validée (#15)` |
| `ci:` | les workflows et les scripts de `.github/` | `ci: pilotage/ exclu de la décision de release (#16)` |
| `test:` | des tests seuls | `test: graine dans la bande voisine (mission 022) (#11)` |

Le préfixe ne fixe pas la version : elle reste calendaire. Il sert à lire l'historique et les notes de release.
