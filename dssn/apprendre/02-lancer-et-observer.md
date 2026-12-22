# 2. Lancer et observer

**Objectif :** démarrer Conversations, savoir s'il va bien, lire ses messages et
ouvrir l'administration.

## Les commandes

Toutes passent par [`dssn/bin/conversations.sh`](../bin/conversations.sh), depuis le
dossier `conversations` :

| Commande | Effet |
|---|---|
| `demarrer` | lance tout ; interface sur http://localhost:3400 |
| `arreter` | arrête tout ; rien n'est supprimé |
| `etat` | liste les conteneurs lancés |
| `preparer` | construit les images ; la première fois, et après une mise à jour |
| `relier-docs` | une seule fois : autorise Conversations dans Docs ([chapitre 9](09-connexion-droits-et-docs.md)) |
| `developper` | interface en mode développement ([chapitre 8](08-l-interface.md)) |
| `tests …` | tests du serveur ([chapitre 11](11-tests.md)) |
| `compose …` | n'importe quelle commande `docker compose`, avec nos réglages |

`demarrer` rend la main en 13 secondes. Le serveur met encore **environ une minute**
à répondre : la clé USB est lente. Pendant ce temps, l'interface s'affiche mais ne
peut pas se connecter.

Le Makefile officiel (`make run`, `make bootstrap`…) n'est pas utilisé : il lancerait
une autre copie, avec les ports d'origine, qui sont ceux de Docs.

## Les adresses

| Adresse | Quoi | Compte |
|---|---|---|
| http://localhost:3400 | l'interface | `impress` / `impress` (celui de Docs) |
| http://localhost:8471/admin/ | l'administration Django | `admin@example.com` / `admin` |
| http://localhost:8471/api/v1.0/swagger/ | la liste des fonctions du serveur, à essayer | — |
| http://localhost:8471/api/v1.0/redoc/ | la même liste, en lecture | — |
| http://localhost:8471/api/v1.0/config/ | les réglages envoyés à l'interface | — |
| http://localhost:9401/rustfs/console/ | la console du stockage | `conversations` / `password` |
| http://localhost:1481 | les courriels attrapés | — |

Ces mots de passe sont ceux du développement, publics dans le dépôt officiel.

## Le compte d'administration

Il n'existe pas au départ. Le créer (c'est ce que fait `make superuser`) :

```bash
bash dssn/bin/conversations.sh compose exec app-dev \
  python manage.py createsuperuser --email admin@example.com --password admin
```

Deux pièges, vus le 22/12/2026 :

- La page de connexion demande « l'adresse e-mail de l'administrateur ». C'est un
  champ à part, `admin_email`, différent de l'adresse de connexion habituelle
  (`email`). Le compte `impress` n'a pas d'`admin_email` : il ne peut pas ouvrir
  l'administration.
- La commande (dans [`demo/management/commands/createsuperuser.py`](../../src/backend/demo/management/commands/createsuperuser.py))
  **remplace toujours le mot de passe**, même si elle répond « Superuser already
  exists ».

## Le serveur va-t-il bien ?

```bash
curl -s -o /dev/null -w "%{http_code}\n" http://localhost:8471/api/v1.0/config/   # 200
curl -s http://localhost:8471/api/v1.0/config/ | python3 -m json.tool | grep -A6 FEATURE_FLAGS
```

Résultat du 22/12/2026 :

```
"FEATURE_FLAGS": {
    "web-search": "disabled",
    "document-upload": "enabled",
    "presentation-generation": "enabled",
    "datagouv-connector": "disabled",
    "docs-link-fetching": "enabled"
```

Ce sont les fonctions allumées : documents joints, diapositives, lecture des liens
Docs. La recherche sur Internet et le connecteur data.gouv.fr sont éteints.

## L'ouvrier Celery va-t-il bien ?

La commande officielle `celery_check` envoie un petit calcul à l'ouvrier :

```bash
bash dssn/bin/conversations.sh compose exec app-dev python manage.py celery_check
```

Résultat : `Celery works! debug_add(2, 3) = 5`. Dans les messages de l'ouvrier, le
calcul a pris 18 ms.

Au démarrage, l'ouvrier affiche la liste de ses tâches (16 le 22/12/2026) :

```bash
bash dssn/bin/conversations.sh compose logs celery-dev | grep -A20 "\[tasks\]"
```

## Lire les messages

```bash
bash dssn/bin/conversations.sh compose logs -f --tail 20 app-dev       # le serveur
bash dssn/bin/conversations.sh compose logs -f --tail 20 celery-dev    # l'ouvrier
bash dssn/bin/conversations.sh compose logs -f app-dev celery-dev      # les deux
```

`Ctrl+C` arrête la lecture, pas le programme.

Les messages du serveur ont une forme fixe (bibliothèque *structlog*) :

```
2026-12-22T07:39:33.444567Z [info] model_called [chat.turn] conversation_id=… elapsed_s=0.4 message_id=…
```

| Morceau | Sens |
|---|---|
| `model_called` | l'événement |
| `[chat.turn]` | qui l'écrit : ici, le suivi d'un tour de parole |
| `conversation_id`, `message_id`, `request_id` | de quoi retrouver tous les messages d'une même question |
| `elapsed_s` | secondes écoulées depuis le début du tour |

Pour suivre une seule conversation :

```bash
bash dssn/bin/conversations.sh compose logs app-dev | grep <identifiant-de-la-conversation>
```

L'identifiant est à la fin de l'adresse de la conversation dans le navigateur :
`http://localhost:3400/chat/<identifiant>`.

Le [chapitre 3](03-le-parcours-d-une-question.md) lit ces messages étape par étape.

## L'administration

Rubriques utiles (http://localhost:8471/admin/) :

| Rubrique | Pour… |
|---|---|
| Chat conversations | lire une conversation, avec sa consommation de jetons |
| Chat conversation attachments | les fichiers joints, et leur état |
| Chat projects | les projets |
| Utilisateurs | les personnes ; leur donner le droit d'administrer |
| Adresses e-mail pour contourner le contrôle d'accès | laisser entrer une adresse précise ([chapitre 9](09-connexion-droits-et-docs.md)) |
| Configuration du site | bandeau d'alerte, texte d'aide de l'assistant |
| Mode de maintenance | fermer l'assistant pendant des travaux |
| Chat Cooldown Settings | faire patienter les gros consommateurs |
| Model Health Settings, Model healths | la santé des modèles ([chapitre 6](06-les-modeles-et-albert.md)) |
| Axes (connexions, échecs) | les tentatives de connexion à l'administration ; blocage après 5 échecs |

## Exercice

1. Créer le compte d'administration, puis se connecter à http://localhost:8471/admin/.
2. Ouvrir « Chat conversations » : chaque ligne est une conversation de `impress`.
3. Lancer `celery_check`, et retrouver `debug_add` dans les messages de l'ouvrier.
4. Poser une question dans l'interface, en gardant ouverts les messages du
   serveur. Repérer `turn_requested`, puis `run_finished`.
