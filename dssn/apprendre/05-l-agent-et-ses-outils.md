# 5. L'agent et ses outils

**Objectif :** comprendre ce que le modèle reçoit avant chaque question (ses
consignes), quels outils il peut appeler, et comment une longue conversation est
résumée.

## Ce qu'est l'« agent »

Le modèle d'Albert ne fait qu'une chose : lire un texte, puis écrire la suite.
L'**agent** l'entoure :

```
                ┌─────────────── l'agent ───────────────┐
 question ───>  │ consignes + historique + question     │ ───> Albert
                │ + liste des outils permis             │
                │                                       │ <─── « appelle calculate(17*23) »
                │ exécute l'outil, renvoie le résultat  │ ───> Albert
                │                                       │ <─── « 17 fois 23 font 391. »
                └───────────────────────────────────────┘
```

C'est la bibliothèque **Pydantic AI** qui fait ces allers-retours. Le code :

| Fichier | Ligne | Rôle |
|---|---|---|
| [`chat/agents/base.py`](../../src/backend/chat/agents/base.py) | 138 | `BaseAgent` : un agent relié à un modèle du fichier `albert.json` |
| [`chat/agents/conversation.py`](../../src/backend/chat/agents/conversation.py) | 107 | `ConversationAgent` : l'agent des conversations |
| [`chat/clients/pydantic_ai.py`](../../src/backend/chat/clients/pydantic_ai.py) | 1680 | `_prepare_tools` : les outils ajoutés à chaque tour |
| [`chat/prompts.py`](../../src/backend/chat/prompts.py) | 10 | `DEFAULT_AGENT_INSTRUCTIONS` : les consignes |
| [`chat/tools/`](../../src/backend/chat/tools) | — | le code des outils |

## Les consignes

Les consignes sont un texte envoyé, caché, avant chaque question. Celles d'origine
font **1 171 mots**, en anglais, en 9 parties :

| Ligne de `prompts.py` | Partie | Contenu |
|---|---|---|
| 16 | *Audience and role* | « tu es l'Assistant IA, déployé par la DINUM pour les agents publics français » |
| 31 | *Capabilities and limits* | ne jamais prétendre avoir créé un fichier |
| 50 | *Tone and style* | vouvoiement, typographie française |
| 72 | *Asking for context* | demander des précisions quand il en manque |
| 98 | *Reliability* | ne pas inventer de références |
| 114 | *French administrative procedures* | renvoyer vers les sites officiels français |
| 136 | *Documents and tools* | comment utiliser documents et outils |
| 154 | *Distress and prevention* | **renvoyer vers le 3114**, numéro français de prévention du suicide |
| 167 | *Mathematics and formatting* | formules et mise en page |

**Pour le Sénégal, ces consignes sont à adapter.** Elles expliquent pourquoi les
réponses prennent souvent la France pour cadre. Le numéro d'urgence, en
particulier, n'est pas le bon.

Elles se remplacent sans toucher au code, par le réglage `AI_AGENT_INSTRUCTIONS`
(`conversations/settings.py`, ligne 731).

### Essai du 22/12/2026

Question : « En une phrase : qui t'a déployé, et pour quels agents publics ? »

| Consignes | Réponse |
|---|---|
| d'origine | « Je suis déployé par la DINUM (Direction interministérielle du numérique) pour accompagner les agents publics français. » |
| une ligne ajoutée à `dssn/env/common` (ci-dessous) | « Je suis un assistant IA déployé dans le cadre du projet DSSN pour accompagner les agents publics du Sénégal. » |

La ligne essayée, retirée ensuite :

```
AI_AGENT_INSTRUCTIONS=Tu es l'assistant IA des agents publics du Sénégal, en essai local (projet DSSN). Réponds en français, avec le vouvoiement, et prends le Sénégal pour cadre.
```

Puis `bash dssn/bin/conversations.sh compose up -d --no-deps app-dev` pour que le
serveur relise ses réglages (environ 30 secondes).

**Attention :** ce réglage **remplace tout le texte**. Une seule ligne fait perdre
les règles de prudence (fiabilité, détresse, fichiers). Pour un vrai usage, partir
du texte complet de `prompts.py`, le traduire et l'adapter, puis le mettre dans un
fichier de réglages, comme les autres ([chapitre 12](12-modifier-sans-casser.md)).
Ce choix revient à l'administration qui déploiera l'assistant.

D'autres consignes s'ajoutent selon le tour : celles de chaque outil, la liste des
documents joints, les consignes du projet, le résumé de la conversation. Même avec
la consigne d'une ligne, la question a coûté 4 476 jetons.

## Les outils

Le fichier des modèles (`albert.json`) a une liste `tools` vide. Les outils sont
ajoutés **par le code**, à chaque tour, par `_prepare_tools` :

| Outil (nom vu par le modèle) | Ajouté par (ligne) | Quand | Code |
|---|---|---|---|
| `self_documentation` | `_setup_self_documentation_tool` (1358) | toujours : décrit l'assistant lui-même | `tools/self_documentation.py` |
| `calculate` | `_setup_calculator_tool` (1343) | toujours | `tools/calculate.py`, `calculator.py` |
| `generate_presentation`, `update_presentation` | `_setup_presentation_tool` (1316) | si les diapositives sont permises (allumé chez nous) | `tools/generate_presentation.py` |
| `web_search` | `_setup_web_search_tool` (1289) | si une recherche web est réglée (éteint chez nous) | `tools/web_search_brave.py`, `…staan.py` |
| `document_search_rag` | `_setup_rag_tools` (1213) | s'il y a des documents joints | `tools/document_search_rag.py` |
| `summarize`, `summarize_project` | idem | idem : résumer un document entier | `tools/document_summarize.py` |
| `describe_tables`, `query_table` | `_setup_tabular_tools` (1260) | s'il y a un tableur joint | `tools/tabular.py`, `tabular.py` |

Le modèle choisit seul d'appeler un outil, d'après sa description. Exemple vu au
[chapitre 3](03-le-parcours-d-une-question.md) : pour « 17 fois 23 », il a appelé
`calculate`, au lieu de calculer de tête.

**La doc officielle n'est plus à jour ici.** [`docs/tools.md`](../../docs/tools.md)
décrit un registre d'outils dans `chat/tools/__init__.py`. Ce registre ne contient
plus que `get_current_weather`, un faux outil météo pour les essais. Les vrais
outils passent par les fonctions `_setup_…` du tableau.

### Ajouter un outil

La méthode actuelle, sur le modèle de la calculatrice :

1. écrire la fonction dans `chat/tools/mon_outil.py`, avec une docstring claire :
   le modèle la lit pour savoir quand l'appeler ;
2. l'ajouter dans `AIAgentService`, avec une fonction `_setup_mon_outil` appelée
   par `_prepare_tools`, comme `_setup_calculator_tool` ;
3. écrire ses tests dans `chat/tests/tools/`.

C'est une modification du code d'origine : à noter dans `dssn/MODIFS.md`
([chapitre 12](12-modifier-sans-casser.md)).

## Les longues conversations

Le modèle ne lit qu'un nombre limité de jetons : 131 072 pour Gemma 4
(`max_token_context` dans `albert.json`). Quand l'historique dépasse sa part de ce
budget, la conversation est **résumée** :

1. au début d'un tour, le serveur voit que l'historique est trop long ;
2. il confie le résumé à Celery (`summarize_conversation_history`), avec le modèle
   `albert-resume` (caché dans le menu) ;
3. l'interface affiche « résumé de la conversation… » ;
4. le modèle reçoit ensuite le résumé, plus les derniers échanges mot pour mot.

La base garde tout l'historique : seul ce qui est envoyé au modèle est raccourci
(champs `history_summary` et `history_summary_checkpoint`). Détails :
[`docs/history-processor.md`](../../docs/history-processor.md).

Si l'ouvrier Celery est arrêté, le tour échoue avec `summarization_failed`.

## Le titre de la conversation

Le titre est les 100 premiers caractères de la première question. Un agent spécial
peut le réécrire en 3 à 5 mots (`TitleGenerationAgent`, `chat/agents/conversation.py`,
ligne 150 ; appelé par `generate_title_if_needed`, `chat/turn/persistence.py`,
ligne 160). C'est **éteint par défaut**, et chez nous : il faudrait régler
`AUTO_TITLE_AFTER_USER_MESSAGES`, par exemple à `2` pour réécrire le titre après la
deuxième question. Un titre changé à la main n'est jamais réécrit
(`title_set_by_user_at`).

Vérifié le 22/12/2026 : après deux questions, le titre est resté
« En deux phrases, qu'est-ce qu'un design system ? ».

## Exercice

1. Lire les lignes 154 à 166 de [`chat/prompts.py`](../../src/backend/chat/prompts.py) :
   la partie *Distress and prevention*.
2. Poser « Combien font 1 250,40 moins 980, en pourcentage de 980 ? » (réponse du
   22/12/2026 : « environ 27,59 % », en 6 secondes). L'écran ne montre pas l'outil, et
   les messages du serveur non plus. La base, si : dans l'administration, « Chat
   conversations », le champ `messages` de la réponse contient une partie
   `tool-calculate` avant le texte. Et `pydantic_messages` montre les quatre
   échanges avec Albert : question, appel de `calculate`, résultat, réponse.
3. Refaire l'essai des consignes : ajouter la ligne `AI_AGENT_INSTRUCTIONS=…` à la
   fin de `dssn/env/common`, relancer `app-dev`, poser la question. Puis **remettre
   le fichier** et relancer :

   ```bash
   git checkout -- dssn/env/common
   bash dssn/bin/conversations.sh compose up -d --no-deps app-dev
   ```
