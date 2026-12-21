#!/usr/bin/env bash
# Compare la branche dssn à la version upstream sur laquelle elle repose.
# Seuls les fichiers d'origine MODIFIÉS ou SUPPRIMÉS peuvent créer des conflits
# lors d'une mise à jour ; les fichiers ajoutés n'en créent jamais.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
base=$(git describe --tags --abbrev=0 --match 'v[0-9]*.[0-9]*.[0-9]*' --exclude '*-*' HEAD)
echo "Base upstream : $base"
echo
echo "Fichiers d'origine modifiés ou supprimés (risque de conflit) :"
git diff --stat --diff-filter=MDR "$base" HEAD -- . ':(exclude)dssn' | sed 's/^/  /'
[ -z "$(git diff --name-only --diff-filter=MDR "$base" HEAD -- . ':(exclude)dssn')" ] && echo "  aucun ✅"
echo
echo "Fichiers ajoutés hors du dossier dssn/ (sans risque) :"
git diff --name-only --diff-filter=A "$base" HEAD -- . ':(exclude)dssn' | sed 's/^/  /'
