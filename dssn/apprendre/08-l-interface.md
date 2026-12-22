# 8. L'interface

**Objectif :** savoir lire le code React de l'interface, la faire tourner en mode
développement, et voir une modification s'afficher aussitôt.

Code : [`src/frontend/apps/conversations/src/`](../../src/frontend/apps/conversations/src).
Langage : TypeScript, avec React 19 et Vite.

## Les deux façons de la lancer

| Mode | Commande | Usage |
|---|---|---|
| finie (*production*) | `conversations.sh demarrer` | l'usage normal ; une modification demande de reconstruire l'image (`preparer`) |
| développement | `conversations.sh developper` | pour modifier : chaque fichier enregistré s'affiche aussitôt |

Les deux utilisent la même adresse, http://localhost:3400, et le même compte.
`developper` arrête l'interface finie ; `demarrer` la remet.

### Mode développement

```bash
bash dssn/bin/conversations.sh developper
```

Mesures du 22/12/2026 :

| Étape | Durée |
|---|---|
| première fois : installation des modules (yarn) | 3 min |
| fois suivantes | 15 s |
| une traduction modifiée, visible dans la page ouverte | 4,1 s |

Les modules ne sont pas dans le dépôt : la clé USB (exFAT) refuse les liens
symboliques de yarn. Ils sont rangés dans le volume Docker
`conversations-dssn-node`, avec le cache de Vite. Ils ne sont réinstallés que si
`src/frontend/yarn.lock` change.

`yarn install` reçoit `--ignore-engines` : un outil de traduction
(`i18next-parser`, dans `packages/i18n`) refuse Node 24, la version de
l'interface. Il ne sert qu'à extraire les textes à traduire.

Messages : `docker logs -f conversations-dssn-interface-dev`.

## Les dossiers

| Dossier | Contenu |
|---|---|
| `App.tsx` | les pages : `/` et `/chat` (nouvelle conversation), `/chat/:id`, `/home` (accueil sans connexion), `/login`, `/401`, `/403`… |
| `api/` | les appels au serveur ; `config.ts` donne l'adresse du serveur |
| `core/` | le démarrage, la lecture des réglages (`config/`) |
| `features/chat/` | **la discussion** : zone de saisie, messages, menu des modèles, documents |
| `features/left-panel/` | la liste des conversations et des projets |
| `features/home/` | l'accueil |
| `features/auth/` | la connexion |
| `features/attachments/` | les fichiers joints |
| `features/banner/`, `features/maintenance/` | bandeau d'alerte, page de maintenance |
| `features/settings/` | les préférences de la personne |
| `cunningham/` | les couleurs et tailles (système de design de La Suite) |
| `i18n/translations.json` | tous les textes traduits |

## La discussion

| Fichier (`features/chat/`) | Rôle |
|---|---|
| `api/useChat.tsx` | envoie la question et lit le flux (AI SDK de Vercel) |
| `components/Chat.tsx` | la page de discussion (1 400 lignes) |
| `components/InputChat.tsx` | la zone de saisie, avec « + » pour joindre |
| `components/ModelSelector.tsx` | le menu des modèles (🤖) |
| `components/MessageItem.tsx` | un message ; menu « ⋯ » (copier, Modifier dans Docs…) |
| `components/MessageEnergyIndicator.tsx` | l'estimation de CO₂ sous une réponse |
| `components/ToolInvocationItem.tsx` | l'affichage de certains outils : lecture des documents, calcul sur un tableur, résumé de la conversation. La calculatrice n'est pas affichée |
| `api/useEditInDocs.tsx` | « Modifier dans Docs » |

`useChat.tsx` (ligne 249, `prepareSendMessagesRequest`) n'envoie que le **dernier**
message : le serveur relit l'historique lui-même
([chapitre 3](03-le-parcours-d-une-question.md)).

## L'adresse du serveur

[`api/config.ts`](../../src/frontend/apps/conversations/src/api/config.ts) prend
`VITE_API_ORIGIN`, ou à défaut l'adresse de la page. Ce réglage est **figé à la
construction** :

| Mode | Valeur | Fixée par |
|---|---|---|
| finie | `http://localhost:8471` | `API_ORIGIN` dans [`dssn/compose.yml`](../compose.yml) |
| développement | `http://localhost:8471` | `conversations.sh developper` |
| tests | `http://test.jest` | `apps/conversations/.env.test` |

## Les langues

`translations.json` contient 6 langues (allemand, anglais, français, néerlandais,
russe, ukrainien). Le serveur n'en propose que 3 dans le menu : anglais, français,
néerlandais (`LANGUAGES` dans http://localhost:8471/api/v1.0/config/). Pas de wolof.

## Couleurs, logo, pied de page

À l'écran, l'interface montre encore les marques d'origine : « DINUM » dans le pied
de page, police Marianne, logo de l'Assistant. Pour l'adapter au DSSN **sans
toucher au code** ([`docs/theming.md`](../../docs/theming.md)) :

| Réglage du serveur | Effet |
|---|---|
| `FRONTEND_CSS_URL` | une feuille de style chargée en plus : couleurs, police |
| `THEME_CUSTOMIZATION_FILE_PATH` | un fichier JSON : pied de page, liens, conditions d'utilisation |
| `FRONTEND_THEME` | un thème Cunningham prédéfini |

Ce travail n'est pas encore fait. La police Marianne et le bloc « République du
Sénégal » demandent un accord avant toute diffusion.

## Exercice : une modification en direct

1. Lancer le mode développement, puis ouvrir http://localhost:3400/home (sans être
   connecté, ou dans une fenêtre privée).
2. Dans `src/frontend/apps/conversations/src/i18n/translations.json`, partie `fr`,
   remplacer `"Votre assistant IA souverain"` par `"Bonjour depuis Dakar"`, puis
   enregistrer.
3. Le titre de l'accueil change en quelques secondes (4,1 s le 22/12/2026).
4. **Remettre le fichier :**

   ```bash
   git checkout -- src/frontend/apps/conversations/src/i18n/translations.json
   ```

5. Revenir à l'interface normale : `bash dssn/bin/conversations.sh demarrer`.

## Exercice : lire un composant

Ouvrir `features/chat/components/MessageEnergyIndicator.tsx`, et suivre d'où vient
la valeur affichée : `co2_impact`, envoyé par le serveur à la fin du flux
([chapitre 3](03-le-parcours-d-une-question.md)), et calculé par Albert.
