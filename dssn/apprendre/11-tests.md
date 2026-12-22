# 11. Les tests

**Objectif :** lancer les tests du serveur et de l'interface sans rien casser, et
savoir les lire.

## Ce qui existe

| Partie | Outil | Où | Taille |
|---|---|---|---|
| serveur | pytest | `src/backend/*/tests/` | 196 fichiers, 2 281 tests |
| interface | Vitest | `src/frontend/apps/conversations/src/**/__tests__/` | 75 fichiers, 573 tests |
| de bout en bout | Playwright | `src/frontend/apps/e2e/` | non lancés ici : ils demandent la copie officielle, avec un faux modèle |

Les tests n'appellent **jamais Albert** : les réponses du modèle sont simulées. Ils
ne coûtent rien et marchent sans Internet.

## Les tests du serveur

```bash
bash dssn/bin/conversations.sh tests                                  # tout (long)
bash dssn/bin/conversations.sh tests chat/tests/test_calculator.py    # un fichier
bash dssn/bin/conversations.sh tests chat/tests/views/chat -n 4       # un dossier, sur 4 processeurs
bash dssn/bin/conversations.sh tests -k "docs" -q                     # ceux dont le nom contient « docs »
```

Ce que fait la commande ([`conversations.sh`](../bin/conversations.sh), `tests`) :

- elle lance PostgreSQL et Redis s'ils dorment ;
- elle utilise **`env.d/test`**, le réglage d'origine prévu pour les tests : ni nos
  réglages, ni la clé Albert ;
- les tests créent leur propre base (`test_conversations`), à côté de la vraie : les
  conversations ne sont pas touchées.

Le `make test` officiel (`bin/pytest`) n'est pas utilisé : il lancerait une seconde
copie de Conversations, avec les ports d'origine.

### Résultats du 22/12/2026

| Commande (après `tests`) | Résultat | Durée totale |
|---|---|---|
| `core/tests/test_models_users.py -q` | 20 réussis | 1 min 09 |
| `chat/tests/test_calculator.py chat/tests/test_calculate_tool.py -q` | 77 réussis | 54 s |
| `chat/tests/views/chat -q -n 4` | 214 réussis | 4 min 16 |
| `-q -n 4` (tout) | **2 281 réussis**, 0 échec | 9 min 06 |

Environ 50 secondes de chaque durée servent à démarrer : c'est la clé USB.

Avertissement fréquent, sans effet sur le résultat :
`Error when trying to teardown test databases … is being accessed by other users`.

### Les tests voient-ils une erreur ?

Essai : casser exprès une ligne, et regarder si les tests le remarquent. Dans
[`chat/calculator.py`](../../src/backend/chat/calculator.py), `_floor_divide`
(ligne 64) arrondit « vers le bas », comme Python. On retire ce détail :

```python
return (a / b).to_integral_value(rounding=ROUND_FLOOR)   # d'origine
return (a / b).to_integral_value()                       # cassé
```

Résultat : **3 échecs**, 74 réussis :

```
FAILED chat/tests/test_calculator.py::test_calculate[-7 // 3--3]
FAILED chat/tests/test_calculator.py::test_calculate[-7 % 3-2]
FAILED chat/tests/test_calculator.py::test_calculate[7.5 % 2-1.5]
```

Les tests ont trouvé l'erreur, avec les nombres qui la montrent. Le fichier a
ensuite été remis : `git checkout -- src/backend/chat/calculator.py`.

### Lire un test

Ouvrir [`chat/tests/test_calculator.py`](../../src/backend/chat/tests/test_calculator.py) :
une liste de calculs et de résultats attendus, passée à une seule fonction
(`@pytest.mark.parametrize`). Ajouter un cas, c'est ajouter une ligne.

Les tests des vues (`chat/tests/views/`) envoient de vraies requêtes au serveur de
test, avec un faux modèle. Les fabriques (`chat/factories.py`, `core/factories.py`)
créent des personnes et des conversations d'essai.

### Nos ajouts n'ont pas de tests

`src/backend/dssn_conversations/` (notre lecteur de PDF) n'a pas de tests à lui. Il
est vérifié à la main ([chapitre 7](07-les-documents-joints.md)) et par
`verifier.sh`. À ajouter si on le modifie.

## Les tests de l'interface

Ils tournent dans le conteneur du mode développement :

```bash
bash dssn/bin/conversations.sh developper            # s'il ne tourne pas déjà
bash dssn/bin/conversations.sh tests-interface       # tout : 573 réussis en 64 s
bash dssn/bin/conversations.sh tests-interface src/api   # un dossier : 22 réussis en 7 s
```

**Piège évité par la commande :** le mode développement fixe l'adresse du serveur
(`VITE_API_ORIGIN=http://localhost:8471`). Les tests attendent la leur
(`http://test.jest`, dans `apps/conversations/.env.test`). Lancés directement avec
`docker exec … npx vitest run`, une vingtaine échouent. `tests-interface` retire
cette adresse avant de lancer les tests.

## Avant d'enregistrer une modification

1. Lancer les tests de la partie touchée (un dossier, pas tout).
2. Si tout passe, lancer `bash dssn/bin/verifier.sh`.
3. Pour une modification importante, lancer tous les tests (9 minutes).

## Exercice

1. Lancer `bash dssn/bin/conversations.sh tests chat/tests/test_calculator.py -q`.
2. Refaire l'essai de la calculatrice : casser la ligne, relancer, lire les 3 échecs,
   puis **remettre le fichier** avec `git checkout -- src/backend/chat/calculator.py`.
   Vérifier avec `git status` qu'il ne reste rien.
3. Dans `test_calculator.py`, ajouter la ligne `("2 + 2", "4"),` au début de la
   première liste (ligne 15), relancer : 74 réussis au lieu de 73. Puis remettre le
   fichier.
