# Conversations × DSSN

Adaptation de [suitenumerique/conversations](https://github.com/suitenumerique/conversations)
(« Assistant IA », l'assistant de discussion de La Suite, licence MIT) au **Design
System du Sénégal (DSSN)**. Même méthode que
[Docs × DSSN](https://github.com/boubacardiallo20/docs-dssn),
[Meet × DSSN](https://github.com/boubacardiallo20/meet-dssn) et
[Dictaphone × DSSN](https://github.com/boubacardiallo20/dictaphone-dssn).

**État au 21/12/2026 : fonctionne en local avec Albert, relié à Docs.** Couleurs
d'origine, pas encore adaptées.

## Principe : rester à jour avec l'original

| Élément | Rôle |
|---|---|
| remote `upstream` | le dépôt officiel suitenumerique/conversations (lecture seule, envoi bloqué) |
| remote `origin` | notre fork : https://github.com/boubacardiallo20/conversations-dssn |
| branche `dssn` | notre travail : une version officielle + nos commits |
| dossier `dssn/` | tout ce qu'on ajoute (réglages, notes, scripts) |

Règle : **on ajoute plutôt qu'on modifie.** Chaque fichier d'origine qu'on doit
quand même modifier est noté dans [MODIFS.md](MODIFS.md).

## Lancer

Docs doit être lancé : Conversations utilise sa connexion.

```bash
(cd ../docs && docker compose start)
bash dssn/bin/conversations.sh preparer      # première fois, et après une mise à jour
bash dssn/bin/conversations.sh relier-docs   # une seule fois : règle Docs et le redémarre
bash dssn/bin/conversations.sh demarrer      # http://localhost:3400
bash dssn/bin/conversations.sh arreter       # rien n'est supprimé
bash dssn/bin/conversations.sh developper    # interface en mode développement (même adresse)
bash dssn/bin/conversations.sh tests …       # tests du serveur, ex. : tests chat/tests/test_calculator.py
bash dssn/bin/conversations.sh tests-interface   # tests de l'interface (mode développement lancé)
```

**Apprendre le code, étape par étape :** [apprendre/](apprendre/README.md), 13
chapitres avec exercices.

Compte : **le même que Docs**, `impress` / `impress`. Qui est déjà connecté à Docs
l'est aussi ici.

## Démonstration avec Albert

![Une note rédigée, un PDF interrogé, la note ouverte dans Docs, puis relue depuis son lien](images/demo.png)

| À essayer | Résultat attendu |
|---|---|
| « Rédige une note de service sur… » | un texte mis en forme, en quelques secondes |
| « + », joindre un PDF, puis poser une question dessus | une réponse tirée du document, même scanné |
| « ⋯ » sous la réponse, puis « Modifier dans Docs » | la réponse s'ouvre dans Docs, sans se reconnecter |
| Coller le lien d'un document Docs et demander un résumé | l'assistant lit le document et cite sa source |
| « Crée une présentation de 4 diapositives sur… » | un fichier PowerPoint à télécharger |

Le document de l'image est inventé.

## Les modèles

Choix dans la zone de saisie. Liste : `src/backend/dssn_conversations/albert.json`.

| Nom affiché | Modèle Albert |
|---|---|
| Gemma 4 (par défaut) | `gemma-4-31b-it` |
| GPT-OSS 120B | `gpt-oss-120b` |
| Ministral 3 | `ministral-3-8b-instruct-2512` |
| DeepSeek V4 Flash | `deepseek-v4-flash-0731` |

Albert retire parfois un modèle : `verifier.sh` compare cette liste à ce qu'il propose.
**PDF :** le modèle de lecture prévu à l'origine n'existe plus chez Albert.
`src/backend/dssn_conversations/ocr.py` envoie les pages scannées en images à
`lightonocr-3-4b` ; les autres PDF sont lus directement.

La clé est copiée de Docs dans `env.d/development/albert.local`, ignoré par git.

## Le lien avec Docs

![Schéma des échanges entre Docs, Meet, Dictaphone, Conversations et Albert](images/liens.png)

- **« Modifier dans Docs »**, sous une réponse, crée un document au nom de la
  personne connectée. Chaque clic crée un nouveau document.
- **Un lien Docs collé** dans une question : l'assistant lit le document, si la
  personne y a accès.
- `relier-docs` ajoute ces droits dans le réglage local de Docs
  (`env.d/development/common.local`), et y active la connexion automatique.
- `eidas1`, niveau de sécurité demandé à l'origine, est retiré des deux côtés : le
  serveur de connexion local ne le connaît pas et redemandait le mot de passe.
- `porte-docs` et `pont-docs` : passage vers Docs, sans mettre les services de
  Conversations sur son réseau.

Pas de lien avec Meet ni Dictaphone ; leurs pages arrivent dans Docs, dont on peut
coller le lien ici.

## Mettre à jour

```bash
bash dssn/bin/maj-upstream.sh       # dernière version stable, ou : … v0.0.33
bash dssn/bin/conversations.sh preparer && bash dssn/bin/conversations.sh demarrer
bash dssn/bin/modifs-upstream.sh    # fichiers d'origine modifiés
bash dssn/bin/verifier.sh           # ports, serveur, modèles (fait par maj-upstream)
git push origin dssn
```

Ne pas utiliser « Sync fork » sur la branche `dssn`, ni proposer cette branche au
dépôt officiel.

## Limites

- **Recherche sur Internet : éteinte.** Elle demande une clé Brave ou Staan. Sans
  elle, l'assistant répond avec ses connaissances et vos documents.
- **Confidentialité :** questions et documents joints sont envoyés à Albert, service
  de l'État français. Ne pas y mettre de données sensibles.
- **Exactitude :** une réponse peut être fausse, à relire. Elle prend souvent la
  France pour cadre (CAF, Assurance Maladie…) : préciser le pays dans la question.
- **Connexion partagée :** Conversations se présente avec l'identifiant de Docs
  (`impress`). En production, lui donner le sien.
- **Police Marianne :** réservée à l'État français, et utilisée dans le modèle de
  présentation d'origine. À remplacer avant toute diffusion.

## Ports

| Service | D'origine | DSSN |
|---|---|---|
| Interface | 3000 | 3400 |
| Serveur | 8071 | 8471 |
| nginx | 8083 | 8483 |
| RustFS | 9000, 9001 | 9400, 9401 |
| Mails | 1081 | 1481 |
| PostgreSQL | 15432 | 16632 |
| Keycloak | 8083 | celui de Docs |
