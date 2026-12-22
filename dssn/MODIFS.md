# Registre des modifications

## Base officielle

| Date | Version upstream | Remarque |
|---|---|---|
| 2026-12-21 | v0.0.32 | création de la branche `dssn` |

## Fichiers d'origine modifiés

Aucun. La liste réelle : `bash dssn/bin/modifs-upstream.sh`.

En cas de conflit lors d'une mise à jour : garder la version officielle, puis
remettre les lignes marquées `DSSN`.

## Fichiers ajoutés

| Fichier | Rôle |
|---|---|
| `dssn/README.md`, `dssn/MODIFS.md` | méthode, lancement, registre |
| `dssn/compose.yml` | ports, passage vers Docs, nom de projet `conversations-dssn` |
| `dssn/env/common` | connexion, Docs, Albert (ajouté avec `git add -f`) |
| `dssn/docs.Caddyfile` | porte vers Docs |
| `dssn/bin/` | lancer, relier à Docs, développer, tester, mettre à jour, vérifier |
| `dssn/apprendre/` | guide « Maîtriser Conversations », 13 chapitres |
| `src/backend/dssn_conversations/` | réglages Django, modèles Albert, lecture des PDF |

## À surveiller lors d'une mise à jour

- Un nouveau service lancé : l'ajouter à `SERVICES` (`conversations.sh`) et à
  `LANCES` (`verifier.sh`).
- `nginx` ne dépend plus de `keycloak` : ce nom mène à la porte vers Docs.
- `ocr.py` complète `OpenAICompatibleOcrParser`, et `conversations.sh` ajoute
  `poppler-utils` à l'image du serveur.
- Côté Docs, `EXTERNAL_API` recopie la valeur d'origine de Docs, plus
  `formatted_content`.
- `developper` lit la version de Node dans `src/frontend/Dockerfile` (`FROM node:… AS
  frontend-deps`), et installe avec `--ignore-engines` (`i18next-parser` refuse
  Node 24). Un nouveau sous-projet yarn (`apps/*`, `packages/*`) demande un
  sous-dossier de plus dans le volume `conversations-dssn-node`.
- `tests` lit `env.d/test` et `env.d/development/postgresql` ; `tests-interface`
  retire `VITE_API_ORIGIN` pour que `apps/conversations/.env.test` s'applique.
