# 1. Vue d'ensemble

**Objectif :** savoir à quoi sert chaque programme de Conversations, et où se trouve
son code.

## Ce que fait Conversations

C'est un assistant de discussion, comme un « ChatGPT » de La Suite. La personne
connectée pose une question, et un modèle d'IA y répond en direct. Chez nous, ce
modèle tourne chez **Albert**, le service d'IA de l'État français. L'assistant sait
aussi :

- lire un document joint (PDF, Word, tableur, image…) et répondre à son sujet ;
- lire un document Docs dont on colle le lien ;
- envoyer une réponse dans Docs (« Modifier dans Docs ») ;
- créer une présentation PowerPoint ;
- calculer juste, avec une calculatrice ;
- ranger des conversations dans des **projets**, qui partagent des documents et
  des consignes.

## Les programmes

Schéma officiel : [`docs/assets/architecture.svg`](../../docs/assets/architecture.svg).

```
 Navigateur ──> frontend (3400) ──> l'interface React, déjà construite
     │
     └──────> app-dev (8471) ── serveur Django : comptes, conversations, l'agent
                 │  │  │
                 │  │  └──> Albert (Internet) : les modèles, la lecture des PDF, la recherche
                 │  └─────> postgresql : la base de données
                 └────────> redis ──> celery-dev : les longs travaux (lire un PDF…)
                                         │
     objectstorage (RustFS, 9400) <──────┘  les fichiers joints
     nginx (8483) : sert les fichiers joints, après accord du serveur
     porte-docs, pont-docs : le seul passage vers Docs (connexion et documents)
```

| Conteneur | Rôle | Code |
|---|---|---|
| `frontend` | l'interface, construite une fois pour toutes (version « finie ») | [`src/frontend/`](../../src/frontend) |
| `app-dev` | le serveur Django ; il fait aussi tourner l'agent | [`src/backend/`](../../src/backend) |
| `celery-dev` | l'ouvrier : lecture et découpage des documents, résumés, diapositives | [`src/backend/chat/tasks.py`](../../src/backend/chat/tasks.py) |
| `postgresql` | la base : personnes, conversations, projets, fichiers | — |
| `redis` | la file d'attente de Celery, et la mémoire rapide du serveur | — |
| `objectstorage` | RustFS, le stockage des fichiers joints | — |
| `createbuckets` | crée le « dossier » de stockage au démarrage, puis s'arrête | [`compose.yml`](../../compose.yml) |
| `nginx` | sert les fichiers joints, après vérification des droits | [`docker/files/etc/nginx/conf.d/`](../../docker/files/etc/nginx/conf.d) |
| `mailcatcher` | attrape les courriels, sans les envoyer | — |
| `porte-docs`, `pont-docs` | ajoutés par nous : passage vers Docs | [`dssn/compose.yml`](../compose.yml), [`dssn/docs.Caddyfile`](../docs.Caddyfile) |

**Absents chez nous, mais prévus à l'origine :**

| Service | Pourquoi il ne tourne pas |
|---|---|
| `keycloak`, `kc_postgresql` | Conversations utilise le serveur de connexion de Docs ([chapitre 9](09-connexion-droits-et-docs.md)) |
| Celery *beat* (planificateur) | il n'est pas dans `compose.yml` : aucune tâche périodique ne tourne ([chapitre 10](10-ou-vont-les-donnees.md)) |
| `frontend-development` | remplacé par `conversations.sh developper` ([chapitre 8](08-l-interface.md)) |
| `app-test` | remplacé par `conversations.sh tests` ([chapitre 11](11-tests.md)) |
| `OpenMockLLM` (`src/OpenMockLLM/`) | faux modèle pour les tests de bout en bout ; nous utilisons Albert |

## Le code, dossier par dossier

| Dossier | Contenu | Taille (lignes, hors tests) |
|---|---|---|
| [`src/backend/chat/`](../../src/backend/chat) | **le cœur** : conversations, agent, outils, documents, modèles | 24 200 |
| [`src/backend/core/`](../../src/backend/core) | personnes, connexion, accès, envoi de fichiers, réglages du site | 3 500 |
| [`src/backend/conversations/`](../../src/backend/conversations) | réglages Django (`settings.py`, 1 800 lignes), Celery, adresses | 2 700 |
| [`src/backend/activation_codes/`](../../src/backend/activation_codes) | ancien système de codes d'accès, gardé en lecture seule | 460 |
| [`src/backend/demo/`](../../src/backend/demo) | données de démonstration, et la commande `createsuperuser` | 230 |
| [`src/backend/dssn_conversations/`](../../src/backend/dssn_conversations) | **ajouté par nous** : réglages, modèles Albert, lecture des PDF | 64 + `albert.json` |
| [`src/frontend/apps/conversations/`](../../src/frontend/apps/conversations) | l'interface React | 21 800 |
| [`src/frontend/apps/e2e/`](../../src/frontend/apps/e2e) | tests de bout en bout (Playwright) | — |
| [`src/helm/`](../../src/helm) | installation sur Kubernetes (production) | — |
| [`src/mail/`](../../src/mail) | modèles de courriels | — |
| [`docs/`](../../docs) | documentation officielle | 4 600 |

Les tests pèsent plus que le code : 47 700 lignes Python, réparties dans
196 fichiers ([chapitre 11](11-tests.md)).

## Dans `chat/`, le cœur

| Sous-dossier ou fichier | Rôle | Chapitre |
|---|---|---|
| `views/` | les adresses appelées par l'interface | 3, 4 |
| `clients/pydantic_ai.py` | **le service qui fait parler le modèle** (1 900 lignes) | 3, 5 |
| `turn/` | les étapes d'un tour : consignes, enregistrement, journal | 3, 5 |
| `agents/` | les agents : conversation, résumé, présentation | 5 |
| `tools/` | les outils : calculatrice, recherche dans les documents, diapositives… | 5 |
| `prompts.py` | les consignes données au modèle | 5 |
| `llm_configuration.py`, `model_routing.py`, `model_health.py` | les modèles, et le choix du modèle | 6 |
| `agent_rag/` | lecture, découpage et recherche dans les documents (avec Albert) | 7 |
| `docs_client.py`, `views/edit_in_docs.py` | le lien avec Docs | 9 |
| `tasks.py` | les tâches Celery | 4, 7 |
| `models.py` | les tables de la base | 4 |

## Les outils techniques

| Côté | Outils |
|---|---|
| serveur | Python 3.14, Django 5.2, Django REST Framework, Celery, **Pydantic AI** (pilotage du modèle) |
| interface | React 19, Vite, TanStack Query, **AI SDK** de Vercel (affichage du flux), Cunningham et ui-kit de La Suite |
| données | PostgreSQL, Redis, RustFS |
| IA | Albert : `gemma-4-31b-it` par défaut ([chapitre 6](06-les-modeles-et-albert.md)) |

Pydantic AI et l'AI SDK de Vercel sont deux bibliothèques libres. La première fait
dialoguer le serveur avec le modèle. La seconde affiche la réponse dans le
navigateur, pendant qu'elle s'écrit.

## Exercice

1. Ouvrir [`src/backend/chat/views/conversations.py`](../../src/backend/chat/views/conversations.py)
   et trouver la fonction `post_conversation` (ligne 251). C'est elle qui reçoit
   chaque question.
2. Ouvrir [`src/backend/dssn_conversations/albert.json`](../../src/backend/dssn_conversations/albert.json) :
   ce sont les 4 modèles proposés à l'écran, plus un modèle caché, utilisé pour les
   résumés.
3. Lister les conteneurs lancés :

   ```bash
   bash dssn/bin/conversations.sh etat
   ```

   Résultat du 22/12/2026 : 10 conteneurs. `createbuckets` n'y figure pas : il
   s'arrête une fois son travail fait. `bash dssn/bin/conversations.sh compose ps -a`
   le montre, avec « Exited (0) ».
