#!/usr/bin/env bash
# Vérifie que les ajouts DSSN conviennent à la version de Conversations présente.
# Construit l'image du serveur ; ne touche ni à la base ni aux programmes lancés.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
conv() { bash dssn/bin/conversations.sh "$@"; }

echo "1/4 Réglages locaux"
conv configurer

echo "2/4 Ports, adresses et réseaux"
conv compose config --format json | python3 -c '
import json, re, sys

CONNUS = {16632, 1481, 9400, 9401, 8471, 8483, 3400}
# Adresses de Docs, voulues ici : connexion (8083) et documents (3000).
DOCS = {"OIDC_OP_AUTHORIZATION_ENDPOINT", "OIDC_REDIRECT_ALLOWED_HOSTS", "DOCS_BASE_URL"}
ORIGINE = re.compile(r"localhost:(3000|8071|8072|8083|8080|9000|1081)\b")
LANCES = {"app-dev", "celery-dev", "nginx", "frontend", "postgresql", "redis",
          "mailcatcher", "objectstorage", "createbuckets", "porte-docs", "pont-docs"}
erreurs = []
services = json.load(sys.stdin)["services"]
for nom, service in services.items():
    if nom not in LANCES:
        continue
    for port in service.get("ports", []):
        if int(port.get("published") or 0) not in CONNUS:
            erreurs.append("%s : port %s à adapter dans dssn/compose.yml" % (nom, port.get("published")))
    if nom != "porte-docs" and {"docs", "lasuite"} & set(service.get("networks") or {}):
        erreurs.append("%s : ne doit pas être sur le réseau de Docs" % nom)
for nom in ("app-dev", "celery-dev"):
    for cle, valeur in services[nom]["environment"].items():
        if cle not in DOCS and ORIGINE.search(str(valeur)):
            erreurs.append("%s : adresse %s à adapter dans dssn/bin/conversations.sh (ports)" % (nom, cle))
print("\n".join("  ✗ " + e for e in erreurs) or "  ✓")
sys.exit(bool(erreurs))'

echo "3/4 Serveur"
conv construire-serveur >/dev/null 2>&1
conv compose run --rm --no-deps -T app-dev python -W ignore manage.py shell -v 0 -c '
from django.conf import settings
from django.urls import get_resolver
assert "http://localhost:3400" in settings.CSRF_TRUSTED_ORIGINS, "réglages DSSN non chargés"
assert settings.LLM_DEFAULT_MODEL_HRID in settings.LLM_CONFIGURATIONS
assert settings.LLM_SUMMARIZATION_MODEL_HRID in settings.LLM_CONFIGURATIONS
assert not get_resolver().check()
print("  ✓")'

echo "4/4 Modèles proposés par Albert"
conv compose run --rm --no-deps -T app-dev python -W ignore manage.py shell -v 0 -c '
import httpx
from django.conf import settings
reponse = httpx.get(settings.ALBERT_API_URL + "/v1/models", timeout=20,
                    headers={"Authorization": "Bearer " + settings.ALBERT_API_KEY})
reponse.raise_for_status()
proposes = {m["id"] for m in reponse.json()["data"]}
absents = {m.model_name for m in settings.LLM_CONFIGURATIONS.values()} | {settings.OCR_MODEL}
absents -= proposes
assert not absents, "modèles à remplacer dans albert.json : %s" % absents
print("  ✓")'
