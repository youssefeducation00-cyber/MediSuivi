import os
import secrets
os.environ.setdefault('DJANGO_SECRET_KEY', secrets.token_urlsafe(48))
os.environ.setdefault('DATABASE_URL', 'postgresql://unused@localhost/unused')
os.environ['DJANGO_DEBUG'] = 'True'
from .settings import *  # noqa: F403
DATABASES = {'default': {'ENGINE': 'django.db.backends.sqlite3', 'NAME': ':memory:'}}
EMAIL_BACKEND = 'django.core.mail.backends.locmem.EmailBackend'
DEFAULT_FROM_EMAIL = 'test@example.test'
# Ordinary tests must never inherit a live provider credential from .env.
# Provider contract tests enable synthetic credentials explicitly.
MEDISUIVI_AI_PROVIDER = 'openai'
MEDISUIVI_AI_API_KEY = ''
MEDISUIVI_AI_MODEL = ''
GEMINI_API_KEY = ''
GEMINI_MODEL = 'gemini-test'
GEMINI_PHOTO_OCR_ENABLED = False
PASSWORD_HASHERS = ['django.contrib.auth.hashers.MD5PasswordHasher']
REST_FRAMEWORK = {**REST_FRAMEWORK, 'DEFAULT_THROTTLE_CLASSES': []}
