"""Réglages Conversations × DSSN : ceux de Conversations, avec les adresses locales de DSSN.

Activation : DJANGO_SETTINGS_MODULE=dssn_conversations.settings
"""

# pylint: disable=wildcard-import,unused-wildcard-import
from conversations.settings import *  # noqa: F403
from conversations.settings import Development as DevelopmentConversations


class Development(DevelopmentConversations):
    """Développement : adresses fixées dans le code de Conversations."""

    CSRF_TRUSTED_ORIGINS = ["http://localhost:8471", "http://localhost:3400"]
