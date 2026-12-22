# 3. Le parcours d'une question

**Objectif :** suivre une question, de la saisie jusqu'à la réponse affichée, et
savoir quel code agit à chaque étape.

## Vue d'ensemble

```
 1. Navigateur : POST /api/v1.0/chats/                      → crée la conversation (vide)
 2. Navigateur : POST /api/v1.0/chats/<id>/conversation/    → envoie la question
 3. Serveur    : vérifie, choisit le modèle, prépare l'agent
 4. Serveur    : ouvre un flux, et répond « au fil de l'eau »
 5. Serveur    : enregistre la question, appelle Albert, relaie chaque morceau
 6. Serveur    : enregistre la réponse complète, ferme le flux
 7. Navigateur : affiche chaque morceau dès qu'il arrive
```

## Ce qui a été mesuré

Question posée le 22/12/2026 dans l'interface : « En deux phrases, qu'est-ce qu'un
design system ? », avec Gemma 4. Temps comptés depuis l'appui sur Entrée :

| Temps | Appel du navigateur |
|---|---|
| 0,06 s | `POST chats/` : création de la conversation |
| 0,24 s | réponse 201 : la conversation existe |
| 0,51 s | `POST chats/<id>/conversation/?model_hrid=albert-gemma` : la question |
| 4,37 s | réponse 200 : le flux s'ouvre, la réponse commence à arriver |

Et du côté du serveur, pour la même question (messages `[chat.turn]`) :

| Temps | Message | Ce qui se passe |
|---|---|---|
| 0 s | `turn_requested` | la question est reçue |
| 3,6 s | `streaming_response_opened` | l'agent est prêt, le flux s'ouvre |
| +0,0 s | `stream_opened` | début du tour (`elapsed_s` repart de 0) |
| +0,3 s | `turn_prepared` | historique et documents lus (ici : rien) |
| +0,4 s | `question_stored` | la question est enregistrée |
| +0,4 s | `model_called` | appel à Albert |
| +2,9 s | `run_finished` | Albert a fini : 3 713 jetons reçus, 64 écrits |
| +3,0 s | `turn_stored`, `stream_closed` | la réponse est enregistrée, le flux fermé |

Les 3,6 secondes de préparation ne valent que pour **la première question après le
démarrage** : le serveur charge alors ses bibliothèques. Pour la question suivante,
il a fallu 0,08 s.

**3 713 jetons envoyés pour une question de 10 mots :** ce sont surtout les
consignes cachées et la description des outils ([chapitre 5](05-l-agent-et-ses-outils.md)).
Avec un appel à la calculatrice (deux allers-retours avec Albert), on monte à 7 467.

## Étape par étape, dans le code

### 1. La conversation est créée

`ChatViewSet` ([`chat/views/conversations.py`](../../src/backend/chat/views/conversations.py),
ligne 92) est une vue Django REST Framework classique : `POST chats/` crée une ligne
`ChatConversation`, avec pour titre les 100 premiers caractères de la question.

### 2. La question arrive

`post_conversation` (ligne 251) :

1. lit les options de l'adresse : `model_hrid`, `force_web_search`, `force_datagouv` ;
2. refuse la question (409) si un fichier du projet est encore en cours d'analyse ;
3. vérifie le contenu (`ChatConversationInputSerializer`, dans
   [`chat/serializers.py`](../../src/backend/chat/serializers.py), ligne 108).
   **Seule la nouvelle question est envoyée** : l'historique est relu dans la base ;
4. **fixe le modèle** à la première question (`resolve_effective_model_hrid`). Une
   conversation garde ensuite toujours le même modèle ;
5. crée le service `AIAgentService` ;
6. renvoie une réponse en flux (`StreamingHttpResponse`, type `text/event-stream`).

### 3. Le tour de parole

Le travail se fait dans `AIAgentService`
([`chat/clients/pydantic_ai.py`](../../src/backend/chat/clients/pydantic_ai.py), ligne 268) :

| Fonction | Ligne | Rôle |
|---|---|---|
| `_stream_content` | 474 | ouvre et ferme le flux ; transforme chaque erreur en message lisible |
| `_run_agent` | 1696 | l'enchaînement des étapes ci-dessous |
| `_prepare_agent_run` | 683 | relit l'historique, sépare texte, images et documents |
| `_handle_input_documents` | 1391 | lit les documents joints et les liens Docs ([chapitre 7](07-les-documents-joints.md)) |
| `_run_history_summary_phase` | 756 | résume une conversation trop longue ([chapitre 5](05-l-agent-et-ses-outils.md)) |
| `_prepare_tools` | 1680 | ajoute les outils permis pour ce tour |
| `_stream_agent_run` | 1787 | appelle le modèle, et relaie sa réponse morceau par morceau |

### 4. Pendant que la réponse s'écrit

Chaque morceau est gardé dans la table `ChatStreamChunk`
([`chat/models.py`](../../src/backend/chat/models.py), ligne 287). Si la page est
rechargée, ou si le serveur s'arrête, la réponse commencée n'est pas perdue : la
question suivante la récupère d'abord (`persist_leftover_chunks`). Une fois le tour
fini, ces morceaux sont effacés : il en restait 0 après notre question.

### 5. La réponse est enregistrée

La conversation est gardée **deux fois** dans la même ligne de la base :

| Champ | Pour qui | Contenu après notre question |
|---|---|---|
| `messages` | l'interface | 2 messages : `user`, `assistant` |
| `pydantic_messages` | le modèle (l'historique de la question suivante) | 2 : `request`, `response` |
| `agent_usage` | les statistiques | `{'promptTokens': 3713, 'completionTokens': 64, 'co2_impact': 5.5e-07}` |

`co2_impact` est l'estimation de CO₂ fournie par Albert, en kilogrammes. L'interface
l'affiche sous la réponse ([chapitre 8](08-l-interface.md)).

## Le flux, vu de près

Le flux suit le format de l'AI SDK de Vercel (version 5) : une ligne `data: {…}` par
événement. Question envoyée directement au serveur : « Réponds en une phrase :
combien font 17 fois 23 ? ». Les morceaux de texte (`…-delta`) sont retirés :

```
data: {"type":"start","messageId":"729af174-…"}
data: {"type":"tool-input-start","toolCallId":"chatcmpl-tool-…","toolName":"calculate"}
data: {"type":"tool-output-available","toolCallId":"chatcmpl-tool-…","output":"17 * 23 = 391"}
data: {"type":"text-start","id":"0"}
data: {"type":"text-end","id":"0"}
data: {"type":"finish","messageMetadata":{"usage":{"promptTokens":7467,"completionTokens":35,"co2Impact":3.7e-7},…}}
data: [DONE]
```

Le modèle n'a pas calculé de tête : il a demandé l'outil `calculate`, a reçu
« 17 * 23 = 391 », puis a écrit « 17 fois 23 font 391. ». En tout : 26 lignes, en
2,9 secondes.

## Exercice : suivre sa propre question

1. Dans un terminal, lire les messages du tour :

   ```bash
   bash dssn/bin/conversations.sh compose logs -f app-dev | grep --line-buffered "chat.turn"
   ```

2. Poser une question dans l'interface. Retrouver les étapes du tableau ci-dessus, et
   le nombre de jetons dans `run_finished`.
3. Poser ensuite « Et en une seule phrase ? » dans la même conversation. Dans
   `turn_prepared`, `history_messages` passe de 0 à 2 : l'historique est relu.
4. Dans l'administration, « Chat conversations », ouvrir la conversation et
   regarder `messages` et `agent_usage`.

## Exercice : parler au serveur sans l'interface

Le flux se lit aussi sans navigateur. Il faut le cookie de session et le jeton
CSRF d'une personne connectée. Le plus simple est de passer par un outil qui pilote
un navigateur (Playwright) : se connecter avec `impress`, puis envoyer
`{"message": {"id": "…", "role": "user", "parts": [{"type": "text", "text": "…"}]}}`
à `chats/<id>/conversation/`, avec l'en-tête `X-CSRFToken`. C'est ainsi qu'a été
obtenu le flux ci-dessus.
