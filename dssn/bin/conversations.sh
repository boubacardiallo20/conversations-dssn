#!/usr/bin/env bash
# Lance Conversations avec les réglages DSSN, sur http://localhost:3400.
#   bash dssn/bin/conversations.sh configurer | relier-docs | preparer | demarrer | developper | tests ... | tests-interface ... | arreter | etat | compose ...
set -euo pipefail
cd "$(dirname "$0")/../.."
export DOCKER_USER="$(id -u):$(id -g)"
DC=(docker compose -f compose.yml -f dssn/compose.yml)
SERVICES=(app-dev celery-dev nginx frontend porte-docs pont-docs)
DOCS=../docs
CLE=env.d/development/albert.local
DEV=conversations-dssn-interface-dev
NODE=$(sed -n 's/^FROM \(node:[0-9a-z.-]*\) AS frontend-deps$/\1/p' src/frontend/Dockerfile)

# Reporte dans un réglage local (ignoré par git) ce qu'une mise à jour de Conversations a
# changé dans son modèle, en gardant les valeurs propres à cet ordinateur.
suivre() {
  local modele="$1" fichier="$2" ancien="$3"
  if [ -e "$ancien" ] && ! cmp -s "$ancien" "$modele"; then
    if git merge-file -p -q "$fichier" "$ancien" "$modele" > "$fichier.nouveau"; then
      cat "$fichier.nouveau" > "$fichier"
      echo "Réglages suivis : $fichier"
    else
      rm -f "$fichier.nouveau"
      echo "À reprendre à la main : $fichier (comparer avec $modele, puis" >&2
      echo "  cp $modele $ancien)" >&2
      return 1
    fi
    rm -f "$fichier.nouveau"
  fi
  cp "$modele" "$ancien"
}

# Ports de Conversations -> ports DSSN.
ports() {
  sed -e 's/localhost:3000/localhost:3400/g' -e 's/localhost:807[12]/localhost:8471/g' \
    -e 's/localhost:8083/localhost:8483/g' -e 's/localhost:9000/localhost:9400/g' "$1"
}

configurer() {
  mkdir -p data/objectstorage data/static data/dssn/modeles
  local modele fichier albert
  for modele in env.d/development/{common,crowdin,postgresql,kc_postgresql}.dist; do
    fichier="${modele%.dist}"
    [ -e "$fichier" ] || cp "$modele" "$fichier"
    suivre "$modele" "$fichier" "data/dssn/modeles/$(basename "$modele")"
  done
  ports env.d/development/common > data/dssn/common
  if [ ! -s "$CLE" ]; then
    # Même clé Albert que Docs, copiée dans un fichier ignoré par git.
    albert=$(grep -hoP '^OPENAI_SDK_API_KEY=\K.+' "$DOCS/env.d/development/common.local" 2>/dev/null | tail -1 || true)
    [ -n "$albert" ] || { echo "Clé Albert absente : écrire ALBERT_API_KEY=… dans $CLE" >&2; exit 1; }
    # La deuxième clé, tirée au hasard, chiffre les jetons de connexion gardés en session.
    (umask 077; printf 'ALBERT_API_KEY=%s\nOIDC_STORE_REFRESH_TOKEN_KEY=%s\n' "$albert" \
      "$(head -c32 /dev/urandom | base64 | tr '+/' '-_')" > "$CLE")
  fi
  # Ce réseau appartient à Docs, qui refuserait un réseau créé par un autre.
  docker network inspect lasuite-network >/dev/null 2>&1 || {
    echo "Lancer Docs d'abord : Conversations utilise sa connexion et son réseau." >&2; exit 1; }
}

# Image du serveur, plus « pdftoppm » qui transforme les pages scannées en images.
construire_serveur() {
  "${DC[@]}" build app-dev
  printf 'FROM conversations-dssn:backend\nUSER root\nRUN apk add --no-cache poppler-utils\nUSER %s\n' "$DOCKER_USER" \
    | docker build -t conversations-dssn:backend -
}

# Autorise Conversations à créer et à lire des documents dans Docs (réglage local de Docs).
relier_docs() {
  local reglages="$DOCS/env.d/development/common.local"
  if grep -q '^OIDC_RESOURCE_SERVER_ENABLED=True' "$reglages"; then
    echo "Docs accepte déjà Conversations."
    return
  fi
  cat >> "$reglages" <<'FIN'

# Conversations × DSSN : documents créés et lus au nom de la personne connectée
OIDC_RESOURCE_SERVER_ENABLED=True
OIDC_RS_CLIENT_ID=impress
OIDC_RS_ALLOWED_AUDIENCES=impress
EXTERNAL_API={"documents": {"enabled": True, "actions": ["list", "retrieve", "create", "children", "formatted_content"]}, "document_access": {"enabled": False, "actions": []}, "document_invitation": {"enabled": False, "actions": []}, "users": {"enabled": True, "actions": ["get_me"]}}
# Déjà connecté à Conversations : Docs s'ouvre sans redemander.
FRONTEND_SILENT_LOGIN_ENABLED=True
# « eidas1 » (niveau de sécurité français) est inconnu ici, et ferait redemander le mot de passe.
OIDC_AUTH_REQUEST_EXTRA_PARAMS={}
FIN
  (cd "$DOCS" && docker compose up -d --no-deps app-dev celery-dev && docker compose exec -T nginx nginx -s reload)
  echo "Docs relié à Conversations."
}

case "${1:-}" in
  configurer) configurer ;;
  relier-docs) relier_docs ;;
  construire-serveur) construire_serveur ;;
  preparer)
    configurer
    # Une image à la fois : en parallèle, Docker 29.1.3 peut planter.
    construire_serveur
    "${DC[@]}" build frontend
    "${DC[@]}" run --rm app-dev sh -c 'python manage.py migrate --noinput && python -W ignore manage.py compilemessages --ignore=".venv/**/*"'
    ;;
  demarrer)
    configurer
    docker rm -f "$DEV" >/dev/null 2>&1 || true
    "${DC[@]}" up -d "${SERVICES[@]}"
    "${DC[@]}" exec -T nginx nginx -s reload
    echo "Conversations : http://localhost:3400 (même compte que Docs : impress / impress)"
    ;;
  developper)
    configurer
    # Un ancien mode développement tient le port de l'interface : le retirer d'abord.
    docker rm -f "$DEV" >/dev/null 2>&1 || true
    [ -n "$NODE" ] || { echo "Version de Node introuvable dans src/frontend/Dockerfile." >&2; exit 1; }
    "${DC[@]}" up -d "${SERVICES[@]}"
    "${DC[@]}" stop frontend
    "${DC[@]}" exec -T nginx nginx -s reload
    # La clé USB (exFAT) refuse les liens symboliques de yarn : les modules de chaque
    # partie, et le cache de Vite, vont dans un volume Docker, jamais dans le dépôt.
    VOL=conversations-dssn-node
    docker run --rm -v "$VOL":/v "$NODE" sh -c \
      "mkdir -p /v/racine /v/app /v/e2e /v/i18n /v/eslint /v/vite && chown -R $DOCKER_USER /v"
    volumes=()
    for part in racine:node_modules app:apps/conversations/node_modules e2e:apps/e2e/node_modules \
      i18n:packages/i18n/node_modules eslint:packages/eslint-config-conversations/node_modules \
      vite:apps/conversations/.vite; do
      volumes+=(--mount "type=volume,src=$VOL,dst=/app/${part#*:},volume-subpath=${part%%:*}")
    done
    lancer=(docker run --user "$DOCKER_USER" -e HOME=/tmp -e YARN_CACHE_FOLDER=/tmp/yarn
      -v "$PWD/src/frontend":/app "${volumes[@]}" -w /app)
    # Réinstaller les modules seulement si yarn.lock a changé.
    "${lancer[@]}" --rm "$NODE" sh -c 'sha1sum yarn.lock | cmp -s - node_modules/.dssn-lock ||
      { echo "Installation des modules (quelques minutes la première fois)…";
        find node_modules apps/*/node_modules packages/*/node_modules -mindepth 1 -delete;
        yarn install --frozen-lockfile --ignore-engines --non-interactive --silent && sha1sum yarn.lock > node_modules/.dssn-lock; }'
    "${lancer[@]}" -d --name "$DEV" -p 127.0.0.1:3400:3400 -w /app/apps/conversations \
      -e PORT=3400 -e VITE_API_ORIGIN=http://localhost:8471 \
      "$NODE" yarn dev --strictPort >/dev/null
    for _ in $(seq 60); do curl -sf -o /dev/null http://localhost:3400 && break; sleep 2; done
    curl -sf -o /dev/null http://localhost:3400 ||
      { echo "L'interface ne répond pas après 2 minutes : docker logs $DEV" >&2; exit 1; }
    echo "Conversations en développement : http://localhost:3400 (compte impress / impress)"
    echo "Chaque fichier enregistré dans src/frontend/apps/conversations/src s'affiche aussitôt."
    echo "Messages : docker logs -f $DEV    Revenir à l'interface normale : bash dssn/bin/conversations.sh demarrer"
    ;;
  tests)
    # Tests du serveur, avec env.d/test, le réglage d'origine prévu pour eux : ni nos
    # réglages, ni la clé Albert. « bin/pytest » lancerait une seconde copie de
    # Conversations, sous le nom de projet « conversations ».
    shift
    "${DC[@]}" up -d --wait postgresql redis
    "${DC[@]}" run --rm --no-deps -T -v "$PWD/env.d:/reglages:ro" app-dev python -c '
import os, sys
env = {}
for nom in ("test", "development/postgresql"):
    for ligne in open("/reglages/" + nom):
        ligne = ligne.strip()
        if ligne and not ligne.startswith("#") and "=" in ligne:
            cle, valeur = ligne.split("=", 1)
            env[cle] = valeur
env.update(DJANGO_SETTINGS_MODULE="conversations.settings", DJANGO_CONFIGURATION="Test",
           PATH=os.environ["PATH"], HOME=os.environ.get("HOME", "/tmp"))
os.execvpe("pytest", ["pytest", "-p", "no:cacheprovider", "--no-cov", *sys.argv[1:]], env)' "$@"
    ;;
  tests-interface)
    # Tests de l'interface, dans le conteneur du mode développement. Ils lisent leur adresse
    # dans apps/conversations/.env.test : retirer celle du mode développement.
    shift
    docker inspect "$DEV" >/dev/null 2>&1 ||
      { echo "Lancer d'abord : bash dssn/bin/conversations.sh developper" >&2; exit 1; }
    docker exec "$DEV" env -u VITE_API_ORIGIN -u PORT npx vitest run "$@"
    ;;
  arreter) docker rm -f "$DEV" >/dev/null 2>&1 || true; "${DC[@]}" stop ;;
  etat) "${DC[@]}" ps ;;
  compose) shift; "${DC[@]}" "$@" ;;
  *) echo "Usage : $0 configurer | relier-docs | preparer | demarrer | developper | tests ... | tests-interface ... | arreter | etat | compose ..."; exit 1 ;;
esac
