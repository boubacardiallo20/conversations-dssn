# 4. Le serveur

**Objectif :** savoir lire le code Django : données, API, réglages, tâches de fond.

Code : [`src/backend/`](../../src/backend). Langage : Python, avec Django, Django
REST Framework, Celery et Pydantic AI.

## Comment une demande est traitée

```
Requête HTTP ──> conversations/urls.py ──> core/urls.py ──> une « vue » (chat/views/…)
                                                              │  vérifie les droits
                                                              │  lit et contrôle les données (serializers.py)
                                                              │  lit ou écrit la base (models.py)
                                                              ├─> fait parler le modèle (clients/pydantic_ai.py)
                                                              └─> confie le long travail à Celery (chat/tasks.py)
```

## Les fichiers à connaître

| Fichier | Rôle |
|---|---|
| [`conversations/settings.py`](../../src/backend/conversations/settings.py) | tous les réglages (1 800 lignes) |
| [`conversations/urls.py`](../../src/backend/conversations/urls.py) | `admin/`, Swagger, puis les adresses de `core` |
| [`core/urls.py`](../../src/backend/core/urls.py) | **toutes** les adresses de l'API, même celles de `chat` |
| [`core/models.py`](../../src/backend/core/models.py) | personnes et réglages du site |
| [`chat/models.py`](../../src/backend/chat/models.py) | conversations, projets, fichiers joints |
| [`chat/views/`](../../src/backend/chat/views) | les fonctions appelées par l'interface |
| [`chat/serializers.py`](../../src/backend/chat/serializers.py) | ce qui entre et sort de l'API, en JSON |
| [`chat/tasks.py`](../../src/backend/chat/tasks.py) | les tâches Celery |
| [`core/authentication/`](../../src/backend/core/authentication) | connexion ([chapitre 9](09-connexion-droits-et-docs.md)) |
| [`core/file_upload/`](../../src/backend/core/file_upload) | envoi des fichiers et analyse antivirus ([chapitre 7](07-les-documents-joints.md)) |
| [`chat/admin.py`](../../src/backend/chat/admin.py), [`core/admin.py`](../../src/backend/core/admin.py) | les pages d'administration |
| `chat/migrations/`, `core/migrations/` | l'histoire des tables (20 et 16 fichiers) |

## Les données

| Classe | Fichier, ligne | Une ligne = |
|---|---|---|
| `User` | `core/models.py`, 120 | une personne connectée |
| `SiteConfiguration` | `core/models.py`, 254 | les réglages du site (une seule ligne) |
| `MaintenanceMode` | `core/models.py`, 317 | le mode maintenance (une seule ligne) |
| `AccessBypassEmail` | `core/models.py`, 425 | une adresse autorisée sans le rôle demandé |
| `ChatProject` | `chat/models.py`, 62 | un projet : un dossier de conversations, avec ses consignes |
| `ChatConversation` | `chat/models.py`, 98 | une conversation, avec tout son historique |
| `ChatStreamChunk` | `chat/models.py`, 287 | un morceau de réponse en cours d'écriture |
| `ChatConversationAttachment` | `chat/models.py`, 378 | un fichier joint (à une conversation ou à un projet) |
| `ModelHealth` | `chat/models.py`, 488 | la dernière santé connue d'un modèle |

Une différence avec Docs ou Dictaphone : **les messages ne sont pas dans une table
à part**. Toute la conversation tient dans des champs JSON de `ChatConversation`
(`messages` et `pydantic_messages`, voir [chapitre 3](03-le-parcours-d-une-question.md)).

Un fichier joint a deux états :

| Champ | Valeurs | Défini dans |
|---|---|---|
| `upload_state` | `pending`, `uploading`, `analyzing`, `file_too_large_to_analyze`, `suspicious`, `ready` | `core/file_upload/enums.py`, ligne 9 |
| `index_state` | `not_indexed`, `indexing`, `indexed`, `failed` | `chat/enums.py`, ligne 21 |

Et une conversation a un état de recherche (`CollectionIndexState`, `chat/enums.py`,
ligne 6) : `unindexed`, `indexing`, `indexed`, `deindexed`, `error`.

## L'API

Toutes les adresses commencent par `/api/v1.0/` :

| Adresse | Vue | Rôle |
|---|---|---|
| `chats/` | `ChatViewSet` (`chat/views/conversations.py`, 92) | liste, création, renommage, suppression |
| `chats/<id>/conversation/` | `post_conversation` (251) | **poser une question** |
| `chats/<id>/stop-streaming/` | `post_stop_streaming` (409) | bouton « arrêter » |
| `chats/<id>/score-message/` | `post_score_message` (444) | pouce levé ou baissé |
| `chats/<id>/edit-in-docs/` | `edit_in_docs` (`chat/views/edit_in_docs.py`, 111) | « Modifier dans Docs » |
| `chats/<id>/attachments/` | `ChatConversationAttachmentViewSet` (`chat/views/attachments.py`, 248) | fichiers d'une conversation |
| `projects/`, `projects/<id>/attachments/` | `ChatProjectViewSet` (`chat/views/projects.py`, 21) | projets et leurs fichiers |
| `llm-configuration/` | `LLMConfigurationView` | la liste des modèles, pour le menu |
| `model-health/`, `assistant-health/` | `chat/views/health.py` | santé des modèles, bandeau d'alerte |
| `chat-cooldown/` | `ChatCooldownView` | temps d'attente imposé |
| `users/me/` | `UserViewSet` (`core/api/viewsets.py`, 111) | la personne connectée |
| `config/` | `ConfigView` (149) | les réglages envoyés à l'interface |
| `authenticate/`, `callback/`, `logout/` | `lasuite.oidc_login` | connexion ([chapitre 9](09-connexion-droits-et-docs.md)) |

La liste complète, à essayer : http://localhost:8471/api/v1.0/swagger/.

**Limites de création** (par personne, réglables) : 20 conversations par heure et
100 par jour ; 10 projets par heure et 100 par jour. Au-delà : erreur 429. Poser une
question dans une conversation existante n'est pas limité ici, mais
« Chat Cooldown Settings » peut imposer une pause aux gros consommateurs.

## Les réglages

`settings.py` est écrit avec *django-configurations* : une classe par usage.

| Classe | Ligne | Usage |
|---|---|---|
| `Base` | 83 | les valeurs communes ; chaque réglage lit sa variable d'environnement |
| `Development` | 1378 | développement (la nôtre en hérite) |
| `Test` | 1432 | les tests |
| `Production` | 1637 | production |

Chez nous, `DJANGO_SETTINGS_MODULE=dssn_conversations.settings`
([`dssn_conversations/settings.py`](../../src/backend/dssn_conversations/settings.py)) :
notre classe `Development` reprend celle d'origine, et change seulement les adresses
autorisées (`CSRF_TRUSTED_ORIGINS`).

Les valeurs viennent, dans l'ordre (la dernière gagne) :

1. `data/dssn/common` : copie de `env.d/development/common`, avec nos ports ;
2. `env.d/development/postgresql` ;
3. [`dssn/env/common`](../env/common) : nos réglages (connexion, Docs, Albert) ;
4. `env.d/development/albert.local` : la clé Albert, ignorée par git.

Voir une valeur réelle :

```bash
bash dssn/bin/conversations.sh compose exec app-dev python manage.py shell \
  -c "from django.conf import settings; print(settings.LLM_DEFAULT_MODEL_HRID)"
# albert-gemma
```

La liste commentée de tous les réglages : [`docs/env.md`](../../docs/env.md).

## Les tâches de fond

Celery reçoit le long travail ([`docs/celery.md`](../../docs/celery.md)). Les tâches
de [`chat/tasks.py`](../../src/backend/chat/tasks.py) :

| Tâche | Ligne | Quand |
|---|---|---|
| `index_project_attachment_task` | 102 | un fichier est ajouté à un projet |
| `parse_and_store_conversation_document_task` | 131 | un document est joint à une question |
| `index_conversation_document_task` | 151 | idem, découpage pour la recherche |
| `reindex_conversation_task` | 209 | reprise d'une vieille conversation dont la recherche a été vidée |
| `summarize_conversation_history` | 225 | une conversation devient trop longue |
| `fetch_model_health_task` | 281 | périodique : santé des modèles |
| `deindex_inactive_collections_task` | 307 | périodique : vider la recherche des vieilles conversations |
| `run_tabular_query_task` | 349 | calcul sur un tableur joint |
| `purge_tabular_results_task` | 392 | périodique : ménage des résultats de calcul |
| `outline_user_template_task`, `build_deck_task` | 487… | création de diapositives |

Les tâches **périodiques** ne tournent pas chez nous : il faudrait le planificateur
Celery *beat*, absent de `compose.yml`.

Certaines tâches sont attendues par la question en cours (lecture d'un document,
diapositives) : le tour de parole patiente jusqu'à leur résultat. Les autres
tournent à part.

## Exercice

1. Ouvrir http://localhost:8471/api/v1.0/swagger/, déplier `chats`, et trouver
   `POST /api/v1.0/chats/{id}/conversation/`.
2. Compter les conversations de chaque personne :

   ```bash
   bash dssn/bin/conversations.sh compose exec app-dev python manage.py shell -c "
   from chat.models import ChatConversation
   from django.db.models import Count
   print(list(ChatConversation.objects.values('owner__email').annotate(n=Count('id'))))"
   ```

3. Dans [`chat/models.py`](../../src/backend/chat/models.py), lire la docstring de
   `ChatConversation` (ligne 98) : elle décrit les champs `messages` et
   `pydantic_messages`.
