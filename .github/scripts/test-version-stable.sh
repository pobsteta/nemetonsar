#!/bin/sh
# Tests de version-stable.sh et garde-fous sur release.yml et sur la DESCRIPTION et le NEWS.md du dépôt.
D=$(cd "$(dirname "$0")" && pwd)
S="$D/version-stable.sh"
W="$D/../workflows/release.yml"
ECHECS=0
verifie() { # nom attendu obtenu
  if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "ECHEC $1 : attendu « $2 », obtenu « $3 »"; ECHECS=$((ECHECS+1)); fi
}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
cd "$T" || exit 1
git init -q .
git -c user.name=t -c user.email=t@example.org commit -q --allow-empty -m init
git tag v2026.12.2
# Faux gh : la release existe sauf si RELEASE_ABSENTE=1.
mkdir bin
printf '#!/bin/sh\n[ "${RELEASE_ABSENTE:-0}" != 1 ]\n' > bin/gh
chmod +x bin/gh
PATH="$T/bin:$PATH"
cas() { # version [version en tête de NEWS]
  printf 'Version: %s\n' "$1" > DESCRIPTION
  printf '# nemetonsar %s\n' "${2:-$1}" > NEWS.md
  "$S" DESCRIPTION NEWS.md 2>/dev/null
}
verifie "version stable : release" "v2026.12.3" "$(cas 2026.12.3)"
verifie "tag existant" "pas de release : le tag v2026.12.2 existe déjà" "$(cas 2026.12.2)"
verifie "tag sur ce commit, release manquante : release" "v2026.12.2" "$(export RELEASE_ABSENTE=1; cas 2026.12.2)"
for v in 2026.12.2.9000 2026.12.2.9001 2026.13.1 2026.07.1 2026.12.0 2026.12.09 1.2.3; do
  verifie "$v non stable" "pas de release : version non stable ($v)" "$(cas "$v")"
done
cas 2026.12.3 2026.12.2.9000 >/dev/null; verifie "NEWS en retard : échec" 1 "$?"
cas 2026.12.1 2026.12.10 >/dev/null; verifie "NEWS 2026.12.10 pour 2026.12.1 : échec" 1 "$?"
"$S" "$D/../../DESCRIPTION" "$D/../../NEWS.md" >/dev/null; verifie "dépôt cohérent" 0 "$?"
git -c user.name=t -c user.email=t@example.org commit -q --allow-empty -m suite
verifie "tag sur un autre commit, release manquante : rien" "pas de release : le tag v2026.12.2 existe déjà" "$(export RELEASE_ABSENTE=1; cas 2026.12.2)"
construit=$(grep -n 'R CMD build --' "$W" | head -1 | cut -d: -f1)
pose=$(grep -n 'git push origin' "$W" | head -1 | cut -d: -f1)
[ "${construit:-999}" -lt "${pose:-0}" ]; verifie "release.yml construit avant de poser le tag" 0 "$?"
grep -qE 'sed -i|git push origin main' "$W"; verifie "release.yml n'écrit pas la version" 1 "$?"
if [ "$ECHECS" -eq 0 ]; then echo "Tous les tests passent."; else echo "$ECHECS échec(s)."; exit 1; fi
