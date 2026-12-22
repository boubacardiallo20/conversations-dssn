# 6. Les modèles et Albert

**Objectif :** savoir quels modèles sont proposés, comment le choix se fait, et
comment ajouter, changer ou retirer un modèle.

## Albert

Albert est le service d'IA de l'État français (https://albert.api.etalab.gouv.fr).
Il propose des modèles libres, avec une adresse compatible avec celle d'OpenAI.
Conversations l'utilise pour trois choses :

| Usage | Modèle |
|---|---|
| répondre aux questions | celui choisi dans le menu |
| lire les pages scannées (OCR) | `lightonocr-3-4b` ([chapitre 7](07-les-documents-joints.md)) |
| découper et retrouver les passages des documents | les « collections » d'Albert, et ses modèles `bge-m3` et `bge-reranker-v2-m3` |

La clé est dans `env.d/development/albert.local`, ignoré par git, copiée de Docs par
`conversations.sh`. **Elle expire le 31/12/2026.**

Modèles proposés par Albert le 22/12/2026 :

| Modèle | Sorte |
|---|---|
| `gemma-4-31b-it`, `gpt-oss-120b`, `ministral-3-8b-instruct-2512`, `deepseek-v4-flash-0731` | écrire du texte |
| `lightonocr-3-4b` | lire une image de page |
| `bge-m3` | transformer un texte en nombres, pour la recherche |
| `bge-reranker-v2-m3` | trier les passages trouvés |
| `whisper-large-v3` | transcrire du son (utilisé par Meet, pas ici) |

## Le fichier des modèles

[`src/backend/dssn_conversations/albert.json`](../../src/backend/dssn_conversations/albert.json),
désigné par `LLM_CONFIGURATION_FILE_PATH` dans [`dssn/env/common`](../env/common).
Deux parties :

```json
{
  "providers": [
    { "hrid": "albert", "base_url": "https://albert.api.etalab.gouv.fr/v1",
      "api_key": "settings.ALBERT_API_KEY", "kind": "openai", "co2_handling": "albert" }
  ],
  "models": [
    { "hrid": "albert-gemma", "model_name": "gemma-4-31b-it",
      "human_readable_name": "Gemma 4 (polyvalent, lit les images)",
      "provider_name": "albert", "is_active": true, "supports_image": true,
      "system_prompt": "settings.AI_AGENT_INSTRUCTIONS", "tools": [],
      "max_token_context": 131072 }
  ]
}
```

| Champ | Sens |
|---|---|
| `hrid` | le nom interne, choisi par nous |
| `model_name` | le nom chez Albert |
| `human_readable_name` | le nom affiché dans le menu |
| `api_key: "settings.ALBERT_API_KEY"` | « prendre la valeur du réglage » : la clé n'est pas dans le fichier |
| `co2_handling: "albert"` | lire l'estimation de CO₂ renvoyée par Albert |
| `is_active` | proposé ou non |
| `supports_image` | peut lire les images jointes |
| `system_prompt` | les consignes ([chapitre 5](05-l-agent-et-ses-outils.md)) |
| `max_token_context` | ce que le modèle peut lire, en jetons |

Les champs sont vérifiés au démarrage par `LLModel`
([`chat/llm_configuration.py`](../../src/backend/chat/llm_configuration.py), ligne 132).
Une faute dans le fichier empêche le serveur de démarrer. Doc officielle :
[`docs/llm-configuration.md`](../../docs/llm-configuration.md).

Nos modèles :

| `hrid` | Menu | Images |
|---|---|---|
| `albert-gemma` | Gemma 4 (polyvalent, lit les images) — **par défaut** | oui |
| `albert-gpt-oss` | GPT-OSS 120B (raisonnement) | non |
| `albert-ministral` | Ministral 3 (léger) | oui |
| `albert-deepseek` | DeepSeek V4 Flash (code) | non |
| `albert-resume` | Résumé (inactif : sert seulement à résumer les longues conversations) | non |

Le modèle par défaut est `LLM_DEFAULT_MODEL_HRID=albert-gemma`, et celui des résumés
`LLM_SUMMARIZATION_MODEL_HRID=albert-resume`, dans `dssn/env/common`.

## Comparaison du 22/12/2026

Même question, « En une phrase, à quoi sert un design system ? », dans une
conversation neuve pour chaque modèle :

| Modèle | Durée | Jetons lus | Jetons écrits | Remarque |
|---|---|---|---|---|
| Gemma 4 | 2,5 s | 3 709 | 50 | réponse claire |
| GPT-OSS 120B | 1,9 s | 3 580 | 96 | réponse claire |
| Ministral 3 | 1,1 s | 4 916 | 53 | le plus rapide, mais deux fautes (« expériences.utilisateurs », « en donnent ») |
| DeepSeek V4 Flash | 2,8 s | 5 078 | 109 | réponse claire |

Chaque modèle découpe le texte à sa façon : les mêmes consignes ne font pas le même
nombre de jetons.

## Le choix du modèle

1. L'interface demande la liste à `GET /api/v1.0/llm-configuration/`, et l'affiche
   dans le menu de la zone de saisie (l'icône 🤖).
2. Elle envoie le choix avec la question : `…/conversation/?model_hrid=albert-gemma`.
3. À la **première** question, le serveur fixe le modèle de la conversation
   (`resolve_effective_model_hrid`, [`chat/model_routing.py`](../../src/backend/chat/model_routing.py),
   ligne 19), dans le champ `model_hrid`.
4. Ensuite, la conversation garde **toujours** ce modèle.

Vérifié : dans la conversation commencée avec Gemma, une question envoyée avec
`model_hrid=albert-ministral` a été traitée par Gemma, et le champ `model_hrid` est
resté `albert-gemma`. Pour changer de modèle, il faut une nouvelle conversation.

## Le modèle de secours

À l'origine, un modèle en panne peut être remplacé automatiquement par un modèle de
secours ([`docs/model-fallback.md`](../../docs/model-fallback.md)). Il faut :

- `LLM_FALLBACK_MODEL_HRID_1` (et `_2`) : les modèles de secours ;
- `MODEL_HEALTH_POLL_PROVIDER=albert` : vérifier la santé des modèles ;
- le planificateur Celery *beat*, qui lance cette vérification chaque minute.

**Rien de cela n'est réglé chez nous.** Si Gemma ne répond plus, les questions
échouent avec un message d'erreur ; choisir un autre modèle dans une nouvelle
conversation.

## Changer la liste

1. Modifier `albert.json` : ajouter un bloc, changer `is_active`, ou changer
   `model_name` quand Albert remplace un modèle.
2. Relancer le serveur et l'ouvrier, qui lisent le fichier au démarrage :

   ```bash
   bash dssn/bin/conversations.sh compose restart app-dev celery-dev
   ```

3. Vérifier que tous nos modèles existent chez Albert :

   ```bash
   bash dssn/bin/verifier.sh
   ```

   Le 22/12/2026 : les 4 vérifications réussies, dont « Modèles proposés par
   Albert », en 52 secondes. Si un modèle a disparu, le message dit lequel remplacer.

**Retirer un bloc du fichier casse les conversations qui l'utilisaient.** D'après le
code (`get_model_configuration`, `chat/llm_configuration.py`, ligne 266), leur
`model_hrid` ne mène plus à rien, et chaque question y produit une erreur du
serveur. Ce cas n'a pas été essayé. Pour retirer un modèle du menu, préférer
`"is_active": false` ; et quand Albert remplace un modèle, changer seulement son
`model_name` en gardant le même `hrid`.

`albert.json` est un fichier à nous (`dssn_conversations/`) : le modifier ne gêne pas
les mises à jour.

## Exercice

1. Lire la liste des modèles d'Albert (la clé n'est pas affichée) :

   ```bash
   bash dssn/bin/conversations.sh compose exec app-dev python -W ignore manage.py shell -v 0 -c '
   import httpx
   from django.conf import settings
   r = httpx.get(settings.ALBERT_API_URL + "/v1/models", timeout=20,
                 headers={"Authorization": "Bearer " + settings.ALBERT_API_KEY})
   for m in sorted(r.json()["data"], key=lambda m: m["id"]): print(m["id"], "|", m.get("type"))'
   ```

2. Dans l'interface, choisir « Ministral 3 » dans le menu, puis poser la même
   question qu'avec Gemma. Comparer la vitesse et la qualité.
3. Dans la même conversation, revenir sur Gemma dans le menu, puis poser une autre
   question. Dans l'administration, le champ `model_hrid` de la conversation n'a
   pas changé.
