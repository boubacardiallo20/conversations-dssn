# 10. Où vont les données

**Objectif :** savoir ce qui est gardé, où, combien de temps, et comment c'est
effacé. C'est la question à se poser avant de laisser quelqu'un utiliser
l'assistant.

## Ce qui part chez Albert

À chaque question, le serveur envoie à Albert (Internet, service de l'État français) :

- les consignes, l'historique de la conversation (ou son résumé) et la question ;
- les images jointes ;
- le texte des documents joints ou des documents Docs collés, et les pages scannées
  à lire.

De plus, **le texte des documents reste chez Albert**, dans une « collection »
propre à la conversation, tant que la conversation existe. Ce que fait Albert de ces
données relève de ses propres règles d'utilisation, pas de notre installation.

**Ne pas y mettre de données sensibles ni personnelles réelles**, tant qu'un accord
n'est pas en place. Tous les exercices de ce guide utilisent des textes inventés.

## Ce qui reste sur cet ordinateur

| Où | Quoi | Combien de temps |
|---|---|---|
| PostgreSQL (`conversations-dssn_postgresql`) | personnes, conversations complètes (questions et réponses), projets, fiches des fichiers | **sans limite** |
| RustFS (`data/objectstorage/`) | les fichiers joints, et leur copie en texte (`.md`) | **sans limite** |
| Redis | file d'attente, résultats de tâches (1 heure), mémoire rapide | court |
| messages des conteneurs | identifiants, nombre de jetons ; **jamais le texte des questions** | jusqu'à la suppression du conteneur |

Les messages du serveur ne contiennent pas le contenu des questions : le code
évite exprès de les écrire (voir `post_conversation`, qui ne note que le nom des
champs en cas d'erreur). Vérifié le 22/12/2026 : après une vingtaine de questions,
les messages de `app-dev` et `celery-dev` ne contenaient ni « design system », ni
« colis », ni « Awa Ndiaye ».

Rien ne part vers les services de mesure prévus à l'origine (Sentry, Langfuse,
PostHog) : ils ne sont pas réglés (`SENTRY_DSN: null`, `POSTHOG_KEY: {}` dans
http://localhost:8471/api/v1.0/config/).

## Aucun ménage automatique chez nous

À l'origine, des tâches périodiques font le ménage :

| Tâche | Effet | Réglage |
|---|---|---|
| `deindex_inactive_collections_task` | vide chez Albert la collection des conversations inactives | `DEINDEX_INACTIVE_COLLECTIONS_CRON` (vide = éteint) |
| `purge_tabular_results_task` | efface les résultats de calcul sur tableur | planifié |

Elles demandent le planificateur Celery *beat*, qui ne tourne pas ici. **Rien ne
s'efface donc tout seul** : ni chez nous, ni chez Albert.

Si une vieille conversation a été vidée chez Albert, elle reste utilisable : à la
question suivante, ses documents sont renvoyés automatiquement
(`reindex_conversation_task`).

## Supprimer une conversation

Dans l'interface, menu de la conversation, « Supprimer la conversation ». Ou
`DELETE /api/v1.0/chats/<id>/`. Il n'y a **pas de corbeille** : c'est immédiat et
définitif.

Ordre suivi par `perform_destroy`
([`chat/views/conversations.py`](../../src/backend/chat/views/conversations.py),
ligne 213) :

1. supprimer la collection chez Albert ;
2. supprimer les fichiers dans RustFS ;
3. supprimer la conversation et ses fiches dans la base.

Une étape en échec est notée dans les messages (`rag_collection_delete_failed`…),
mais n'empêche pas les suivantes.

**Essai du 22/12/2026**, sur la conversation de la note inventée
([chapitre 7](07-les-documents-joints.md)) :

| Contrôle | Avant | Après |
|---|---|---|
| collection n° 410620 chez Albert | 200 (existe) | 404 (n'existe plus) |
| fichiers dans RustFS | 2 (le PDF et sa copie `.md`) | 0 |
| lignes dans la base (conversation, fichiers) | 1 et 2 | 0 et 0 |

Durée de la suppression : 1,2 s.

## Supprimer une personne

Dans l'administration, « Utilisateurs », supprimer la personne efface aussi ses
conversations et projets de la base (suppression en cascade). Mais **pas** ses
fichiers dans RustFS, ni ses collections chez Albert : `perform_destroy` n'est pas
appelé dans ce cas. D'après le code, il faut donc d'abord supprimer ses
conversations depuis l'interface. Ce cas n'a pas été essayé.

## Exercice

1. Joindre une note inventée à une question. Dans l'administration, « Chat
   conversations », noter le `collection_id` de la conversation.
2. Vérifier que la collection existe chez Albert (la clé n'est pas affichée) :

   ```bash
   bash dssn/bin/conversations.sh compose exec app-dev python -W ignore manage.py shell -v 0 -c '
   import httpx
   from django.conf import settings
   r = httpx.get(settings.ALBERT_API_URL + "/v1/collections/<collection_id>", timeout=20,
                 headers={"Authorization": "Bearer " + settings.ALBERT_API_KEY})
   print(r.status_code)'
   ```

3. Supprimer la conversation dans l'interface, puis relancer la commande : `404`.
