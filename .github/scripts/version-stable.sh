#!/bin/sh
# Décide de la publication d'après la Version de DESCRIPTION, comme nemeton.
# Usage : version-stable.sh [DESCRIPTION [NEWS.md]]
# Écrit « vAAAA.M.N » si la version est stable et sans tag, sinon « pas de release : <raison> », code 0.
# Tag déjà posé sur HEAD sans release GitHub (gh) : écrit « vAAAA.M.N » pour la créer.
# Code 1 : version stable différente de la tête de NEWS.md.
set -eu
v=$(sed -n 's/^Version:[[:space:]]*//p' "${1:-DESCRIPTION}" | tr -d '[:space:]')
if ! printf '%s\n' "$v" | grep -Eq '^[0-9]{4}\.([1-9]|1[0-2])\.[1-9][0-9]*$'; then
  echo "pas de release : version non stable ($v)"
  exit 0
fi
tete=$(grep -m1 '^# ' "${2:-NEWS.md}" || true)
if [ "$tete" != "# nemetonsar $v" ]; then
  echo "erreur : DESCRIPTION porte $v, la tête de NEWS.md est « $tete »" >&2
  exit 1
fi
if tag=$(git rev-parse -q --verify "refs/tags/v$v^{commit}") &&
  { [ "$tag" != "$(git rev-parse HEAD)" ] || gh release view "v$v" >/dev/null 2>&1; }; then
  echo "pas de release : le tag v$v existe déjà"
else
  echo "v$v"
fi
