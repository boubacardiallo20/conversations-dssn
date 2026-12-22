# 9. Connexion, droits et Docs

**Objectif :** comprendre comment on se connecte, qui a le droit d'entrer, et
comment Conversations parle à Docs au nom de la personne connectée.

## Une seule connexion pour Docs et Conversations

Conversations n'a pas son propre serveur de connexion : il utilise celui de Docs
(Keycloak, royaume `impress`, http://localhost:8083). C'est voulu : une personne
connectée à l'un l'est aussi à l'autre, et Conversations peut agir dans Docs en son
nom.

```
Navigateur ──> localhost:3400 ──> « Connexion »
          ──> localhost:8471/api/v1.0/authenticate/
          ──> localhost:8083 (Keycloak de Docs) : identifiant et mot de passe
          ──> localhost:8471/api/v1.0/callback/ : le serveur reçoit les jetons
          ──> localhost:3400 : connecté
```

Réglages, dans [`dssn/env/common`](../env/common) :

| Réglage | Valeur | Sens |
|---|---|---|
| `OIDC_OP_AUTHORIZATION_ENDPOINT` | `http://localhost:8083/realms/impress/…` | la page de connexion, vue par le navigateur |
| `OIDC_OP_TOKEN_ENDPOINT`, `…USER_ENDPOINT`, `…JWKS_ENDPOINT` | `http://nginx:8083/…` | les mêmes services, vus par le serveur |
| `OIDC_RP_CLIENT_ID` | `impress` | Conversations se présente avec l'identifiant de Docs |
| `OIDC_AUTH_REQUEST_EXTRA_PARAMS` | `{}` | retire `eidas1`, niveau de sécurité français inconnu ici |
| `OIDC_STORE_ACCESS_TOKEN`, `OIDC_STORE_REFRESH_TOKEN` | `True` | garder les jetons, pour parler à Docs |

**`nginx:8083` vu du serveur.** Dans le réseau de Conversations, le nom `keycloak`
mène à `porte-docs` ([`dssn/docs.Caddyfile`](../docs.Caddyfile)), qui renvoie vers
le nginx de Docs. Le nginx de Conversations sert aussi de relais vers ce
`keycloak`. Ainsi, les services de Conversations ne sont pas mis sur le réseau de
Docs ; seul `porte-docs` l'est.

Code : [`core/authentication/backends.py`](../../src/backend/core/authentication/backends.py),
`OIDCAuthenticationBackend` (ligne 60), construit sur la bibliothèque commune de
La Suite (`django-lasuite`).

**En production :** donner à Conversations son propre identifiant de client, au lieu
de `impress`.

## Qui a le droit d'entrer

Trois réglages possibles ([`docs/env.md`](../../docs/env.md), partie *Access control*) :

| Réglage | Effet |
|---|---|
| `OIDC_ALLOWED_ROLES` | seulement les personnes qui ont ce rôle dans le serveur de connexion |
| `OIDC_ALLOWED_EMAIL_DOMAINS` | seulement certaines adresses, par exemple `*.gouv.sn` |
| aucun des deux | tout compte connu du serveur de connexion |

**Chez nous : aucun des deux.** Tout compte du royaume `impress` de Docs peut entrer.

Exceptions : l'administration, rubrique « Adresses e-mail pour contourner le
contrôle d'accès » (`AccessBypassEmail`, `core/models.py`, ligne 425), laisse entrer
une adresse précise sans le rôle ou le domaine demandé. Le contrôle est refait à
chaque connexion. Le refus mène à la page `/unauthorized/`
(`core/authentication/views.py`, ligne 19). Ce cas n'a pas été essayé ici.

Les anciens « codes d'activation » (`activation_codes/`) ne servent plus : la
rubrique reste visible en lecture seule.

## L'administration

C'est un accès à part, par `admin_email` et mot de passe
([chapitre 2](02-lancer-et-observer.md)). Les tentatives sont comptées par
*django-axes* : après 5 échecs, la connexion à l'administration est bloquée
15 minutes (`RATE_LIMIT_ADMIN_LOGIN_FAILURE_LIMIT`, `…COOLOFF_HOURS=0.25`).

## Bandeau d'alerte et maintenance

Sans redémarrer, depuis l'administration ([`docs/service_status.md`](../../docs/service_status.md)) :

| Rubrique | Effet |
|---|---|
| Configuration du site, `status_banner_…` | un bandeau en haut de l'écran (info, alerte…), avec dates de début et de fin |
| Mode de maintenance | toute l'interface affiche une page de maintenance |

## Le lien avec Docs

Doc officielle : [`docs/interoperabilities.md`](../../docs/interoperabilities.md).

Conversations appelle l'API externe de Docs (`/external_api/v1.0/`), **avec le jeton
de la personne connectée**. Docs vérifie ce jeton auprès de Keycloak : il agit
donc au nom de cette personne, avec ses droits.

Code : [`chat/docs_client.py`](../../src/backend/chat/docs_client.py), `DocsClient`
(ligne 134).

| Fonction | Appel à Docs | Pour |
|---|---|---|
| `create_document` (156) | `POST documents/`, avec un fichier `.md` | « Modifier dans Docs » |
| `fetch_document_markdown` (174) | `GET documents/<id>/formatted-content/?content_format=markdown` | lire un lien Docs collé |

Côté Docs, `conversations.sh relier-docs` a ajouté ces droits, une seule fois, dans
`../docs/env.d/development/common.local` (ignoré par git) : `EXTERNAL_API` avec
`create` et `formatted_content`, et `OIDC_RESOURCE_SERVER_ENABLED=True`.

Le chemin réseau : `app-dev` → `pont-docs` (qui ouvre `localhost:3000` dans
`app-dev`) → `porte-docs` → Docs. Conversations accepte une adresse Docs en `https`
ou en `localhost` seulement, d'où ce relais.

### « Modifier dans Docs », essai du 22/12/2026

Sous la réponse sur la note inventée ([chapitre 7](07-les-documents-joints.md)) :
`POST chats/<id>/edit-in-docs/` avec `{"message_id": "<id de la réponse>"}`.

- Réponse en 0,8 s : `201`, avec `docId` et `docUrl` (`http://localhost:3000/docs/<id>/`).
- Dans Docs : un document de `impress`, titré
  « [L'Assistant] nouveau document 22 12 2026 08:15.md ». Le « .md » final vient du
  nom du fichier envoyé.
- Chaque clic crée un **nouveau** document.

Ce document d'essai a ensuite été mis à la corbeille de Docs.

### Lire un lien Docs, essai du 22/12/2026

Question : « Que dit ce document, en une phrase ? http://localhost:3000/docs/<id>/ »

- Réponse en 3,6 s : « Pendant les travaux, le courrier doit être déposé à
  l'accueil du bâtiment A, ouvert de 8 h 30 à 16 h. »
- Dans le flux : l'outil `document_parsing`. Dans les messages du serveur :
  `docs_links_read`.
- Le texte est lu **une fois** et gardé comme une pièce jointe (*snapshot*). Une
  modification faite ensuite dans Docs n'est vue que si on recolle le lien.

Seuls les liens qui commencent par `DOCS_BASE_URL` (`http://localhost:3000/`) sont
lus. Si la personne n'a pas accès au document dans Docs, le modèle le dit.

## Exercice

1. Dans une fenêtre privée, se connecter à Conversations (http://localhost:3400),
   puis ouvrir Docs (http://localhost:3000) : Docs s'ouvre sans demander le mot de
   passe (vérifié le 22/12/2026). Chaque programme garde ensuite **sa propre
   session** : se déconnecter de l'un ne devrait donc pas déconnecter tout de suite
   l'autre (pas essayé).
2. Dans l'administration, « Utilisateurs » : retrouver `impress`, et voir qu'il
   n'a pas d'« adresse e-mail de l'administrateur ».
3. Dans l'interface, sous une réponse, menu « ⋯ », « Modifier dans Docs » : le
   document s'ouvre dans Docs. Penser à le supprimer ensuite.
4. Copier l'adresse d'un document Docs à vous, et demander à l'assistant de le
   résumer.
