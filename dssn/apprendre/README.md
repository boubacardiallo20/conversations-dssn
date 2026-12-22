# Maîtriser Conversations, étape par étape

Ce guide apprend à lire, faire tourner et modifier le code de Conversations, nommé
« L'Assistant » ou « Assistant IA » à l'écran. Il part de la documentation
officielle (dossier [`docs/`](../../docs), en anglais), vérifiée sur le code de la
version v0.0.32. Il ajoute ce qu'elle ne dit pas pour notre installation : nos ports,
nos commandes, Albert, le lien avec Docs, et des exercices à faire sur cet
ordinateur.

Chaque exercice a été essayé le 22/12/2026, avec Docs et Conversations lancés. Les
numéros de ligne cités valent pour v0.0.32. Après une mise à jour, s'ils ne tombent
plus juste, chercher le nom de la fonction.

La méthode est la même que pour les guides de Meet (`../meet/dssn/apprendre/`) et de
Dictaphone (`../dictaphone/dssn/apprendre/`). Si vous les avez lus, les chapitres 2,
11 et 12 vous seront familiers.

## Le parcours

| Étape | Chapitre | Vous saurez… |
|---|---|---|
| 1 | [Vue d'ensemble](01-vue-d-ensemble.md) | à quoi sert chaque programme, et où est son code |
| 2 | [Lancer et observer](02-lancer-et-observer.md) | démarrer, lire les messages, ouvrir l'administration |
| 3 | [Le parcours d'une question](03-le-parcours-d-une-question.md) | suivre une question, de la saisie jusqu'à la réponse affichée |
| 4 | [Le serveur](04-le-serveur.md) | lire le code Django : données, API, tâches de fond, réglages |
| 5 | [L'agent et ses outils](05-l-agent-et-ses-outils.md) | comment le modèle reçoit ses consignes et appelle des outils |
| 6 | [Les modèles et Albert](06-les-modeles-et-albert.md) | choisir, ajouter ou retirer un modèle |
| 7 | [Les documents joints](07-les-documents-joints.md) | ce que devient un PDF joint, et comment l'assistant le lit |
| 8 | [L'interface](08-l-interface.md) | lire le code React et le modifier en direct |
| 9 | [Connexion, droits et Docs](09-connexion-droits-et-docs.md) | comptes, accès, et le lien avec Docs |
| 10 | [Où vont les données](10-ou-vont-les-donnees.md) | ce qui est gardé, où, et comment c'est effacé |
| 11 | [Les tests](11-tests.md) | lancer les tests sans rien casser |
| 12 | [Modifier sans casser](12-modifier-sans-casser.md) | changer Conversations et rester à jour |
| 13 | [Dépannage](13-depannage.md) | trouver la cause d'une panne |

## Avant de commencer

Conversations a besoin de Docs, qui lui prête sa connexion :

```bash
cd /media/impact01/KINGSTON1/RESEARCH/DOCS_DSSN
(cd docs && docker compose start)
cd conversations
bash dssn/bin/conversations.sh demarrer     # http://localhost:3400, compte impress / impress
```

## Lire la documentation officielle

Conversations n'a pas de site de documentation : ses pages sont dans `docs/`, et se
lisent directement sur GitHub ou dans l'éditeur. Le schéma général est
`docs/assets/architecture.svg`.

| Page officielle | Sujet | Chapitre ici |
|---|---|---|
| `docs/architecture.md` | les programmes et leur rôle | 1 |
| `docs/celery.md` | les tâches de fond | 2, 4 |
| `docs/env.md` | tous les réglages | 4, 9 |
| `docs/tools.md`, `docs/tools/` | les outils de l'agent (en partie dépassé, voir chapitre 5) | 5 |
| `docs/history-processor.md` | le résumé des longues conversations | 5 |
| `docs/llm-configuration.md` | le fichier des modèles | 6 |
| `docs/model-fallback.md` | le modèle de secours | 6 |
| `docs/attachments.md` | les documents joints (770 lignes) | 7 |
| `docs/project-file-indexing.md` | les documents d'un projet | 7 |
| `docs/file-upload-modes.md` | comment un fichier part du navigateur | 7 |
| `docs/presentations.md` | la création de diapositives | 5 |
| `docs/theming.md` | changer les couleurs et le logo | 8 |
| `docs/interoperabilities.md` | le lien avec Docs | 9 |
| `docs/service_status.md` | bandeau d'alerte et mode maintenance | 9 |
| `docs/errors.md`, `docs/troubleshoot.md`, `docs/logging.md` | erreurs et messages | 13 |

## Petit lexique

| Mot | Sens |
|---|---|
| serveur, *backend* | le programme Django qui décide (comptes, conversations, droits) |
| interface, *frontend* | le programme React affiché dans le navigateur |
| modèle, *LLM* | le programme d'IA qui écrit les réponses ; ici, chez Albert |
| agent | le modèle, avec ses consignes et ses outils |
| outil, *tool* | une fonction que le modèle peut demander d'appeler (calculatrice…) |
| consignes, *system prompt* | le texte caché, envoyé au modèle avant chaque question |
| tour, *turn* | une question et sa réponse |
| jeton, *token* | un morceau de mot ; les modèles comptent en jetons |
| flux, *stream* | la réponse envoyée morceau par morceau, pendant qu'elle s'écrit |
| RAG | chercher dans les documents les passages utiles, puis les donner au modèle |
| collection | chez Albert, l'ensemble des documents d'une conversation, découpés pour la recherche |
| OCR | lecture d'un texte sur une image (page scannée) |
| ouvrier Celery, *worker* | un programme qui fait les longs travaux à part (lecture des PDF…) |
| *upstream* | le dépôt officiel suitenumerique/conversations |
