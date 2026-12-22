# 7. Les documents joints

**Objectif :** savoir ce que devient un fichier joint à une question, comment
l'assistant le lit (y compris une page scannée), et où chercher en cas de problème.

Doc officielle : [`docs/attachments.md`](../../docs/attachments.md) (770 lignes),
[`docs/file-upload-modes.md`](../../docs/file-upload-modes.md),
[`docs/project-file-indexing.md`](../../docs/project-file-indexing.md).

## Ce qui est accepté

| Sorte | Formats | Comment le modèle le lit |
|---|---|---|
| images | PNG, JPEG, GIF, WebP | vues directement, si le modèle lit les images (Gemma, Ministral) |
| PDF | PDF | texte extrait ; page scannée lue par OCR |
| documents | Word, Excel, PowerPoint, texte, Markdown, CSV | convertis en texte (outil *MarkItDown*) |

Limites : **10 Mo** par fichier (`ATTACHMENT_MAX_SIZE`), 2 000 pages par PDF
(`ATTACHMENT_PARSE_MAX_PDF_PAGES`).

## Le parcours mesuré

Le 22/12/2026, dans l'interface : joindre `note-fictive.pdf` (une page, 1,7 Ko, une
note de service **inventée**), puis demander « D'après ce document, où déposer le
courrier pendant les travaux, et à quelles heures ? ».

Le fichier ne part qu'**à l'envoi de la question**. Temps comptés depuis l'appui
sur Entrée :

| Temps | Appel | Rôle |
|---|---|---|
| 0 s | `POST chats/` | la conversation est créée |
| +0,3 s | `POST chats/<id>/attachments/` | le serveur crée la fiche du fichier, et donne une adresse d'envoi signée |
| +1,0 s | `PUT localhost:9400/conversations-media-storage/…` | le navigateur envoie le fichier **directement au stockage** (RustFS), sans passer par le serveur |
| +1,1 s | `POST chats/<id>/attachments/<fichier>/upload-ended/` | « envoi fini » : le serveur vérifie le fichier |
| +2,2 s | `POST chats/<id>/conversation/` | la question part |

Puis, côté serveur :

| Message | Où | Sens |
|---|---|---|
| `attachment_scan_safe` | `app-dev` | l'analyse antivirus dit « sain » |
| `turn_prepared documents=1` | `app-dev` | le tour voit un document |
| `task_enqueued index_conversation_document_task` | `app-dev` | lecture confiée à l'ouvrier |
| `pdf_analyzed recommended_method=text_extraction` | `celery-dev` | le PDF contient du vrai texte |
| `task_succeeded duration_ms=1104` | `celery-dev` | lu et envoyé à Albert en 1,1 s |
| `model_called elapsed_s=1.7` | `app-dev` | la question part enfin chez le modèle |

Réponse : « Pendant les travaux, le courrier doit être déposé à l'accueil du
bâtiment A, qui est ouvert de 8 h 30 à 16 h. » Juste.

## Ce qui est gardé

| Où | Quoi |
|---|---|
| RustFS, *bucket* `conversations-media-storage` | le PDF, sous `<conversation>/attachments/<identifiant>.pdf` |
| idem | sa copie en texte, `….pdf.md` |
| base, `ChatConversationAttachment` | deux lignes : `note-fictive.pdf` et `note-fictive.pdf.md`, état `ready` |
| **chez Albert** | une **collection** (n° 410620 ici), avec le texte découpé ; son numéro est dans `collection_id` de la conversation |

Le texte du document est donc **envoyé et gardé chez Albert**, pas seulement le
temps de la réponse ([chapitre 10](10-ou-vont-les-donnees.md)).

## Comment le modèle lit le document

Deux façons, choisies selon la taille
([`document_context_builder.py`](../../src/backend/chat/document_context_builder.py)) :

| Cas | Méthode |
|---|---|
| petit document | son texte est mis **en entier** dans les consignes du tour (`full-context`) |
| gros document | le modèle a l'outil `document_search_rag` : il pose une question à la collection d'Albert, qui renvoie les passages utiles (RAG) |

La part réservée aux documents est la moitié de ce que le modèle peut lire
(`DOCUMENT_CONTEXT_BUDGET_RATIO=0.5`), moins une marge de 1 000 jetons.

Notre note tenait en entier : la question a coûté 4 792 jetons, contre 3 709 sans
document. Le modèle n'a appelé aucun outil.

## Les pages scannées (OCR)

[`chat/agent_rag/document_converter/parser.py`](../../src/backend/chat/agent_rag/document_converter/parser.py),
`analyze_pdf` (ligne 114), regarde chaque page : s'il y a assez de texte, il le
prend tel quel ; sinon, il passe par l'OCR.

L'OCR prévu à l'origine (`mistral-ocr`) n'existe plus chez Albert. Notre lecteur,
[`dssn_conversations/ocr.py`](../../src/backend/dssn_conversations/ocr.py), le
remplace :

1. `pdftoppm` transforme la page en image PNG (1 540 pixels au plus grand côté) ;
2. l'image part chez Albert, au modèle `lightonocr-3-4b` ;
3. le texte lu revient en Markdown.

Il est choisi par `RAG_DOCUMENT_PARSER=dssn_conversations.ocr.AlbertOcrParser`, dans
[`dssn/env/common`](../env/common). `pdftoppm` est ajouté à l'image du serveur par
`conversations.sh preparer` (paquet `poppler-utils`).

**Essai du 22/12/2026 :** la même note, transformée en image (aucun texte
lisible directement). Question : « D'après ce document scanné, jusqu'à quand les
colis sont-ils gardés, et qui contacter ? »

| Message (`celery-dev`) | Valeur |
|---|---|
| `pdf_analyzed` | `recommended_method=ocr`, 1 page |
| `pdf_ocr_started`, `ocr_used` | lecture par Albert |
| `task_succeeded` | 2,5 s |

Réponse : « …les colis de plus de 5 kg seront gardés jusqu'au 25 janvier. La
personne à contacter est Mme Awa Ndiaye, au poste 2140. » Juste, nom et numéro
inventés compris.

## L'antivirus

Chaque fichier passe par une analyse avant d'être donné au modèle
(`MALWARE_DETECTION`). En développement, l'analyse est **factice**
(`DummyBackend`) : tout fichier est déclaré sain. En production, il faut un vrai
service d'analyse.

## Les projets

Un projet (menu de gauche) regroupe des conversations. Ses fichiers sont lus **une
fois, à l'ajout**, par `index_project_attachment_task`. Toutes les conversations du
projet peuvent ensuite les interroger. Leur état est `index_state` : `not_indexed`,
`indexing`, `indexed` ou `failed`. Un fichier en échec peut être relancé
(`projects/<id>/attachments/<fichier>/reindex/`).

Tant qu'un fichier du projet est **en cours d'analyse antivirus**, toute question
dans le projet est refusée (erreur 409, `project_files_indexing`).

## Où chercher en cas de problème

| Symptôme | Où regarder |
|---|---|
| le fichier ne part pas | messages du navigateur ; RustFS lancé ? (`etat`) |
| « fichier suspect » | `upload_state` dans l'administration (« Chat conversation attachments ») |
| la réponse ignore le document | messages de `celery-dev` : `pdf_analyzed`, `task_failed` |
| PDF scanné illisible | `celery-dev` : `ocr_…` ; puis `bash dssn/bin/verifier.sh` (le modèle `lightonocr-3-4b` existe-t-il encore ?) |
| erreurs de lecture | [`docs/errors.md`](../../docs/errors.md), partie *RAG / Document Parsing Errors* |

## Exercice

1. Fabriquer une note inventée (traitement de texte, export PDF), sans aucune donnée
   réelle. La joindre, et poser une question dont la réponse est dedans.
2. Suivre l'ouvrier pendant ce temps :

   ```bash
   bash dssn/bin/conversations.sh compose logs -f celery-dev | grep --line-buffered "pdf_\|ocr\|task_"
   ```

3. Imprimer la note sur papier, la scanner (ou la photographier, puis enregistrer en
   PDF), et recommencer : `recommended_method=ocr` doit apparaître.
4. Dans la console RustFS (http://localhost:9401/rustfs/console/, `conversations` /
   `password`), ouvrir `conversations-media-storage` et retrouver le fichier et sa
   copie `.md`.
