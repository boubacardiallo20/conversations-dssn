# 13. Dépannage

**Objectif :** trouver vite la cause d'une panne.

Les cas viennent des essais du 22/12/2026, du code et de la doc officielle. Ceux
qui ont été vus pour de vrai sont marqués ✔.

## La méthode

1. **Quel conteneur ?** `bash dssn/bin/conversations.sh etat` : tous « Up » ?
2. **Quel message ?** `bash dssn/bin/conversations.sh compose logs --tail 50 app-dev`
   (puis `celery-dev`).
3. **Quelle étape ?** Repérer le dernier message `[chat.turn]` d'une question
   ([chapitre 3](03-le-parcours-d-une-question.md)) : la panne est juste après.
4. **Les réglages sont-ils bons ?** `bash dssn/bin/verifier.sh` (52 secondes).

## Au démarrage

| Symptôme | Cause | Solution |
|---|---|---|
| ✔ l'interface s'affiche, mais « Connexion » ne mène nulle part ; `curl localhost:8471` répond `000` | le serveur démarre encore (environ une minute sur la clé USB) | attendre ; suivre `compose logs -f app-dev` jusqu'à « Watching for file changes » |
| « Lancer Docs d'abord » | le réseau `lasuite-network` de Docs n'existe pas | `(cd ../docs && docker compose start)` |
| « Clé Albert absente » | `env.d/development/albert.local` manque, et Docs n'a pas de clé | écrire `ALBERT_API_KEY=…` dans ce fichier |
| ✔ port 3400 déjà pris | le mode développement tourne encore | `bash dssn/bin/conversations.sh demarrer` le retire |

## Connexion

| Symptôme | Cause | Solution |
|---|---|---|
| ✔ l'administration refuse `admin@example.com` | le mot de passe a été remplacé : `createsuperuser` l'écrase **toujours** | relancer la commande avec le mot de passe voulu ([chapitre 2](02-lancer-et-observer.md)) |
| ✔ l'administration refuse `impress` | il faut une « adresse e-mail de l'administrateur » (`admin_email`), que `impress` n'a pas | utiliser `admin@example.com` |
| administration bloquée | 5 échecs : *django-axes* bloque 15 minutes | attendre, ou effacer les « Tentatives de connexion » dans l'administration |
| Keycloak redemande le mot de passe à chaque fois | `eidas1` demandé (réglage d'origine) | vérifier `OIDC_AUTH_REQUEST_EXTRA_PARAMS={}` dans `dssn/env/common` et côté Docs |

## Les questions

| Ce que voit la personne | Cause probable | Où regarder |
|---|---|---|
| « Désolé, une erreur s'est produite. Veuillez réessayer. » | erreur non classée ; **d'après le code, une clé Albert expirée (erreur 401) donne ce message** (pas essayé) | `app-dev` ; la clé expire le **31/12/2026** |
| « Unable to reach the AI inference provider… » (en anglais : pas de traduction française) | Albert injoignable : Internet coupé, DNS | `model_connection_error` dans `app-dev` |
| ✔ « Requête ralentie. Disponible à nouveau dans … secondes. » | trop de conversations ouvertes dans l'heure (20 par défaut) | attendre ; ou changer la limite ([chapitre 12](12-modifier-sans-casser.md)) |
| erreur 409 dans un projet | un fichier du projet est encore en analyse | « Chat conversation attachments » dans l'administration |
| « Summarization failed. Please try again later. » | conversation trop longue, et le résumé a échoué | `celery-dev` lancé ? `summarize_conversation_history` |
| un modèle a disparu, ou répond « erreur interne » | Albert l'a retiré (`model_not_found`) | `bash dssn/bin/verifier.sh`, puis [chapitre 6](06-les-modeles-et-albert.md) |

Liste officielle des codes d'erreur : [`docs/errors.md`](../../docs/errors.md).
Plusieurs messages n'ont pas de traduction française : ils s'affichent en anglais.

## Essai : l'ouvrier Celery arrêté

1. `bash dssn/bin/conversations.sh compose stop celery-dev`
2. Joindre un PDF et poser une question.
3. L'écran affiche « Extraction des documents : note-fictive.pdf… » **sans fin, et
   sans message d'erreur**. Côté serveur : `chunk_still_running` toutes les minutes.
4. `bash dssn/bin/conversations.sh compose start celery-dev` : l'ouvrier prend la
   tâche en attente, lit le PDF, et la réponse s'écrit. Ici, 3 min 28 s après la
   question : « D'après le document, le poste à contacter est le 2140 (Mme Awa
   Ndiaye). »

La réponse est enregistrée même si la page a été fermée entre-temps : elle
s'affiche au rechargement. Une question **sans** document ne passe pas par
l'ouvrier (aucune tâche Celery dans les messages) : elle devrait donc fonctionner
sans lui.

## Les documents

| Symptôme | Où regarder |
|---|---|
| le fichier reste « en cours d'envoi » | RustFS lancé ? `curl -s -o /dev/null -w "%{http_code}" http://localhost:9400/` répond `403` s'il tourne |
| ✔ « Extraction des documents… » sans fin | `celery-dev` lancé ? (essai ci-dessus) |
| la réponse ignore le document | `celery-dev` : `pdf_analyzed`, `task_failed` ; [chapitre 7](07-les-documents-joints.md) |
| PDF scanné mal lu | `celery-dev` : `ocr_used` ; `verifier.sh` pour le modèle `lightonocr-3-4b` |
| un lien Docs n'est pas lu | le lien commence-t-il par `http://localhost:3000/docs/` ? La personne y a-t-elle accès ? Si Docs répond 403 à toutes les lectures : relancer `conversations.sh relier-docs` |
| « Modifier dans Docs » échoue | Docs lancé ? `app-dev` : `edit_in_docs_…` (`token_rejected`, `access_denied`, `unreachable`) |

## Mode développement et tests

| Symptôme | Cause | Solution |
|---|---|---|
| ✔ `EPERM: operation not permitted, symlink` | la clé USB (exFAT) refuse les liens symboliques | déjà réglé : les modules vont dans le volume `conversations-dssn-node` |
| ✔ `The engine "node" is incompatible with this module` | `i18next-parser` refuse Node 24 | déjà réglé : `--ignore-engines` |
| ✔ `getaddrinfo EAI_AGAIN registry.yarnpkg.com` | coupure réseau passagère pendant l'installation | relancer `developper` |
| ✔ beaucoup de tests de l'interface échouent sur `localhost:3000` ou `localhost:8471` | l'adresse du mode développement écrase celle des tests | passer par `conversations.sh tests-interface` ([chapitre 11](11-tests.md)) |
| ✔ `Error when trying to teardown test databases … being accessed by other users` | avertissement à la fin des tests du serveur | sans effet sur le résultat |

## Où sont les choses

| Quoi | Où |
|---|---|
| clé Albert | `env.d/development/albert.local` (ignoré par git) |
| nos réglages | `dssn/env/common`, `dssn/compose.yml`, `src/backend/dssn_conversations/` |
| réglages recopiés avec nos ports | `data/dssn/common` (refait à chaque `demarrer`) |
| fichiers joints | `data/objectstorage/` |
| base de données | volume Docker `conversations-dssn_postgresql` |
| modules de l'interface (mode développement) | volume Docker `conversations-dssn-node` |
| réglages côté Docs | `../docs/env.d/development/common.local` |

## Repartir de zéro (avec prudence)

Effacer la base efface **toutes les conversations**. À ne faire que si elles ne
servent plus, et après en avoir parlé :

```bash
bash dssn/bin/conversations.sh arreter
docker volume rm conversations-dssn_postgresql      # toutes les conversations
bash dssn/bin/conversations.sh preparer             # recrée les tables
bash dssn/bin/conversations.sh demarrer
```

Les collections chez Albert ne sont pas effacées par cette commande
([chapitre 10](10-ou-vont-les-donnees.md)) : supprimer d'abord les conversations
depuis l'interface.
