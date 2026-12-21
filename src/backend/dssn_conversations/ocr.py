"""Lecture des PDF avec Albert.

Albert ne propose plus le modèle attendu par Conversations (« mistral-ocr ») et son
modèle de lecture n'accepte que des images. Un PDF qui contient du texte est lu
directement ; une page scannée est transformée en image, puis envoyée à Albert.

Demande OCR_BATCH_PAGES=1 : une page par envoi.
"""

import base64
import subprocess

from django.conf import settings

from chat.agent_rag.document_converter.parser import OpenAICompatibleOcrParser

# Plus grand côté de l'image, en pixels : lisible, et borné quelle que soit la page.
TAILLE_IMAGE = 1540


def page_en_image(pdf: bytes) -> bytes:
    """Première page du PDF, en PNG."""
    commande = ["pdftoppm", "-png", "-singlefile", "-scale-to", str(TAILLE_IMAGE), "-"]
    return subprocess.run(commande, input=pdf, capture_output=True, check=True, timeout=60).stdout


class AlbertOcrParser(OpenAICompatibleOcrParser):
    """Lecteur de Conversations, avec des images au lieu de morceaux de PDF."""

    def build_ocr_payload(
        self, name: str, page_content: bytes, start_index: int, end_index: int
    ) -> dict:
        """Demande de lecture d'une page."""
        image = base64.standard_b64encode(page_en_image(page_content)).decode()
        return {
            "model": settings.OCR_MODEL,
            "messages": [
                {
                    "role": "user",
                    "content": [
                        {
                            "type": "image_url",
                            "image_url": {"url": f"data:image/png;base64,{image}"},
                        }
                    ],
                }
            ],
            "stream": False,
        }
