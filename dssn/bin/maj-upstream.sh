#!/usr/bin/env bash
# Met la branche dssn à jour avec une version officielle de suitenumerique/conversations.
# Usage : bash dssn/bin/maj-upstream.sh [tag]   (défaut : dernière version stable)
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
branche=${BRANCHE_DSSN:-dssn}
if [ "$(git branch --show-current)" != "$branche" ]; then
  echo "Placez-vous d'abord sur la branche $branche : git checkout $branche" >&2; exit 1
fi
if [ -n "$(git status --porcelain)" ]; then
  echo "Des modifications ne sont pas commitées : commitez-les d'abord." >&2; exit 1
fi
git fetch upstream --tags --prune
tag=${1:-$(git tag --sort=-v:refname | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' | head -1)}
git rev-parse -q --verify "$tag^{commit}" >/dev/null || { echo "Version inconnue : $tag" >&2; exit 1; }
actuel=$(git describe --tags --abbrev=0 --match 'v[0-9]*.[0-9]*.[0-9]*' --exclude '*-*' HEAD)
echo "Version actuelle : $actuel   →   cible : $tag"
if git merge-base --is-ancestor "$tag" HEAD; then echo "Déjà à jour."; exit 0; fi
echo "Fichiers d'origine touchés par dssn ET modifiés en amont (risque de conflit) :"
risques=$(comm -12 <(git diff --name-only "$actuel" HEAD -- . ':(exclude)dssn' | sort) \
                   <(git diff --name-only "$actuel" "$tag" | sort))
echo "${risques:-  aucun}"
git merge --no-ff -m "⬆️(dssn) mise à jour upstream $actuel → $tag" "$tag" || {
  echo
  echo "Conflits à résoudre (git status, aide dans dssn/MODIFS.md), puis :"
  echo "  git commit && bash dssn/bin/verifier.sh"
  echo "Pour abandonner : git merge --abort"
  exit 1; }
echo "Fusion réussie. Vérification des ajouts DSSN…"
if bash dssn/bin/verifier.sh; then
  echo "✅ Ajouts DSSN compatibles avec $tag. Il reste à :"
  echo "   1. bash dssn/bin/conversations.sh preparer && bash dssn/bin/conversations.sh demarrer"
  echo "   2. poser une question, puis noter la mise à jour dans dssn/MODIFS.md"
else
  echo "❌ Un ajout DSSN ne convient plus à $tag : corriger avant d'aller plus loin." >&2
  echo "   (revenir en arrière : git reset --hard HEAD~1)" >&2
  exit 1
fi
