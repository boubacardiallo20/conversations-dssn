# 12. Modifier sans casser

**Objectif :** changer Conversations tout en restant capable de prendre chaque
nouvelle version de l'original.

Même méthode que pour Meet et Dictaphone
(`../dictaphone/dssn/apprendre/11-modifier-sans-casser.md`).

## La règle : ajouter plutôt que modifier

Quand l'original sort une nouvelle version, `maj-upstream.sh` la fusionne avec
notre branche `dssn`. Un fichier **ajouté** par nous ne crée jamais de conflit. Un
fichier d'origine **modifié** par nous peut en créer un. D'où cet ordre :

| Ordre | Façon de faire | Exemple chez nous | Risque de conflit |
|---|---|---|---|
| 1 | un **réglage** (variable d'environnement) | connexion, Docs, Albert dans [`dssn/env/common`](../env/common) | aucun |
| 2 | un **fichier à côté**, que Conversations sait lire | [`dssn/compose.yml`](../compose.yml) ; [`albert.json`](../../src/backend/dssn_conversations/albert.json), désigné par `LLM_CONFIGURATION_FILE_PATH` | aucun |
| 3 | un **module qui hérite** du code d'origine | [`dssn_conversations/settings.py`](../../src/backend/dssn_conversations/settings.py) ; [`ocr.py`](../../src/backend/dssn_conversations/ocr.py), qui complète le lecteur de PDF | faible |
| 4 | **modifier** un fichier d'origine | aucun à ce jour | réel : à noter dans [MODIFS.md](../MODIFS.md) |

Conversations a énormément de réglages : tout ce qui est écrit `values.…Value(…)`
dans [`settings.py`](../../src/backend/conversations/settings.py) se change par une
variable du même nom. La liste commentée : [`docs/env.md`](../../docs/env.md).

## Où mettre quoi

| Je veux changer… | Où |
|---|---|
| une limite, une adresse, une fonction allumée ou éteinte | une ligne dans `dssn/env/common`, puis `bash dssn/bin/conversations.sh compose up -d --no-deps app-dev celery-dev` |
| les modèles proposés | `src/backend/dssn_conversations/albert.json` ([chapitre 6](06-les-modeles-et-albert.md)) |
| les consignes de l'assistant | `AI_AGENT_INSTRUCTIONS` ([chapitre 5](05-l-agent-et-ses-outils.md)) |
| les couleurs, la police, le pied de page | `FRONTEND_CSS_URL`, `THEME_CUSTOMIZATION_FILE_PATH` ([chapitre 8](08-l-interface.md)) |
| un bandeau d'alerte, la maintenance | l'administration, sans redémarrer ([chapitre 9](09-connexion-droits-et-docs.md)) |
| un port, un conteneur | `dssn/compose.yml` |
| un réglage écrit en dur dans `Development` | `dssn_conversations/settings.py` (une classe qui hérite) |
| un mot de l'interface | `src/frontend/apps/conversations/src/i18n/translations.json` : fichier d'origine (ordre 4) ; le noter |
| un nouvel outil pour l'agent | `chat/clients/pydantic_ai.py` : fichier d'origine (ordre 4) ; à préparer avec soin |

## Exercice : une limite plus basse

Combien de conversations une personne peut-elle ouvrir par heure ? 20 à l'origine
([chapitre 4](04-le-serveur.md)). Le changer ne touche aucune ligne de
Conversations.

1. Créer une branche d'essai :

   ```bash
   git switch -c essai-limite refs/heads/dssn
   ```

2. Ajouter à la fin de `dssn/env/common` :

   ```env
   # Essai : au plus 2 nouvelles conversations par heure et par personne.
   API_CONVERSATION_CREATE_HOURLY_THROTTLE_RATE=2/hour
   ```

3. Relancer le serveur (environ 40 secondes) :

   ```bash
   bash dssn/bin/conversations.sh compose up -d --no-deps app-dev
   ```

4. Ouvrir de nouvelles conversations. Au-delà de la limite, le serveur refuse.
   Essai du 22/12/2026, avec un compte qui en avait déjà ouvert plusieurs dans
   l'heure : refus immédiat, erreur 429, « Requête ralentie. Disponible à nouveau
   dans 2203 secondes. ».
5. `bash dssn/bin/modifs-upstream.sh` : toujours « aucun ✅ ».
6. Abandonner l'essai :

   ```bash
   git checkout -- dssn/env/common
   git switch dssn && git branch -D essai-limite
   bash dssn/bin/conversations.sh compose up -d --no-deps app-dev
   ```

   Pour le garder : `git add -f dssn/env/common`, puis un commit (voir plus bas).

## Si un fichier d'origine doit vraiment changer

1. Changer le moins de lignes possible ; marquer la ligne d'un commentaire `DSSN`
   (en JSON, impossible : le noter seulement dans MODIFS.md).
2. Le noter dans [MODIFS.md](../MODIFS.md) : fichier, modification, raison, date.
3. Vérifier : `bash dssn/bin/modifs-upstream.sh` liste les fichiers d'origine
   touchés.
4. Lancer les tests de la partie touchée ([chapitre 11](11-tests.md)).
5. Si la correction sert à tous, la proposer à l'original : elle disparaîtra alors
   de nos modifications.

## Travailler avec git

```bash
git status                                    # ce qui a changé
git diff                                      # le détail
git switch -c mon-essai refs/heads/dssn       # une branche d'essai
git add …  &&  git commit -m "✨(dssn) ce que ça fait"
git switch dssn  &&  git merge mon-essai      # garder l'essai
```

- Écrire `refs/heads/dssn` : la branche et le dossier `dssn/` portent le même
  nom, et git peut les confondre.
- Les fichiers de `dssn/env/` sont ignorés par une règle de Conversations : les
  ajouter avec `git add -f`. Ne jamais y mettre de clé ni de mot de passe réels ; la
  clé Albert reste dans `env.d/development/albert.local`.
- Ne jamais pousser vers `upstream` : l'envoi y est bloqué exprès
  (`INTERDIT-lecture-seule`). Notre copie est `origin`
  (`boubacardiallo20/conversations-dssn`).

## Prendre une nouvelle version de l'original

```bash
bash dssn/bin/maj-upstream.sh                # fusionne la dernière version stable, puis vérifie
bash dssn/bin/conversations.sh preparer      # reconstruit les images (une à la fois)
bash dssn/bin/conversations.sh demarrer      # poser une question, joindre un PDF
```

`maj-upstream.sh` refuse de travailler s'il reste des modifications non
enregistrées. Il annonce les fichiers à risque, fusionne, puis lance
`verifier.sh`. En cas de conflit, il s'arrête et dit quoi faire.

Le 22/12/2026, la dernière version de l'original est v0.0.32, la nôtre.

`verifier.sh` (52 secondes) contrôle quatre choses, dont la présence de nos modèles
chez Albert ([chapitre 6](06-les-modeles-et-albert.md)).

Points à surveiller après une mise à jour (détail dans [MODIFS.md](../MODIFS.md)) :

- un nouveau service : l'ajouter à `SERVICES` dans `conversations.sh` ;
- le lecteur de PDF d'origine a-t-il changé ? `ocr.py` en hérite ;
- la version de Node de l'interface (`src/frontend/Dockerfile`) : `developper` la
  lit automatiquement ;
- `docs/tools.md` et les fonctions `_setup_…` de `pydantic_ai.py`, si un outil
  nous intéresse.

## À retenir

- D'abord un réglage, ensuite un fichier à côté, puis un héritage ; modifier
  l'original en dernier, et le noter.
- Une branche d'essai ne coûte rien et protège `dssn`.
- Après chaque mise à jour : `verifier.sh`, puis une vraie question avec un document.
