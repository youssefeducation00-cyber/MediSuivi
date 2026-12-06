from datetime import timedelta
from pathlib import Path
import environ

BASE_DIR = Path(__file__).resolve().parent.parent
env = environ.Env(DJANGO_DEBUG=(bool, False))
environ.Env.read_env(BASE_DIR / '.env')
SECRET_KEY = env('DJANGO_SECRET_KEY')
DEBUG = env.bool('DJANGO_DEBUG', default=False)
ALLOWED_HOSTS = env.list('DJANGO_ALLOWED_HOSTS', default=['localhost', '127.0.0.1'])
INSTALLED_APPS = [
    'django.contrib.admin', 'django.contrib.auth', 'django.contrib.contenttypes',
    'django.contrib.sessions', 'django.contrib.messages', 'django.contrib.staticfiles',
    'rest_framework', 'rest_framework_simplejwt.token_blacklist', 'corsheaders',
    'drf_spectacular', 'accounts', 'medical', 'questions', 'knowledge',
]
MIDDLEWARE = [
    'config.middleware.private_api_responses',
    'django.middleware.security.SecurityMiddleware', 'corsheaders.middleware.CorsMiddleware',
    'django.contrib.sessions.middleware.SessionMiddleware', 'django.middleware.common.CommonMiddleware',
    'django.middleware.csrf.CsrfViewMiddleware', 'django.contrib.auth.middleware.AuthenticationMiddleware',
    'django.contrib.messages.middleware.MessageMiddleware', 'django.middleware.clickjacking.XFrameOptionsMiddleware',
]
ROOT_URLCONF = 'config.urls'
TEMPLATES = [{'BACKEND': 'django.template.backends.django.DjangoTemplates', 'DIRS': [], 'APP_DIRS': True,
              'OPTIONS': {'context_processors': ['django.template.context_processors.request',
                         'django.contrib.auth.context_processors.auth', 'django.contrib.messages.context_processors.messages']}}]
WSGI_APPLICATION = 'config.wsgi.application'
DATABASES = {'default': env.db('DATABASE_URL')}
if DATABASES['default']['ENGINE'] != 'django.db.backends.postgresql':
    raise environ.ImproperlyConfigured('DATABASE_URL must use PostgreSQL.')
DATABASES['default']['CONN_MAX_AGE'] = 60
DATABASES['default']['CONN_HEALTH_CHECKS'] = True
DATABASES['default'].setdefault('OPTIONS', {})['connect_timeout'] = env.int('DATABASE_CONNECT_TIMEOUT', default=5)
if env.bool('DATABASE_SSL_REQUIRE', default=not DEBUG):
    DATABASES['default']['OPTIONS']['sslmode'] = env(
        'DATABASE_SSL_MODE', default='require' if DEBUG else 'verify-full')
    if env('DATABASE_SSL_ROOT_CERT', default=''):
        DATABASES['default']['OPTIONS']['sslrootcert'] = env('DATABASE_SSL_ROOT_CERT')
AUTH_USER_MODEL = 'accounts.User'
AUTH_PASSWORD_VALIDATORS = [
    {'NAME': 'django.contrib.auth.password_validation.UserAttributeSimilarityValidator'},
    {'NAME': 'django.contrib.auth.password_validation.MinimumLengthValidator'},
    {'NAME': 'django.contrib.auth.password_validation.CommonPasswordValidator'},
    {'NAME': 'django.contrib.auth.password_validation.NumericPasswordValidator'},
]
LANGUAGE_CODE = 'fr'
LANGUAGES = [('fr', 'Français'), ('ar', 'العربية')]
TIME_ZONE = 'Africa/Casablanca'
USE_I18N = True
USE_TZ = True
STATIC_URL = 'static/'
STATIC_ROOT = BASE_DIR / 'staticfiles'
MEDIA_ROOT = Path(env('MEDISUIVI_MEDIA_ROOT', default=str(BASE_DIR / 'private_media')))
DEFAULT_AUTO_FIELD = 'django.db.models.BigAutoField'
CORS_ALLOWED_ORIGINS = env.list('CORS_ALLOWED_ORIGINS', default=[])
# Flutter chooses a new web port on a plain `flutter run`. Keep this exception
# restricted to loopback origins and development; production uses explicit URLs.
CORS_ALLOWED_ORIGIN_REGEXES = (
    [r'^http://(?:localhost|127\.0\.0\.1|\[::1\]):[0-9]{1,5}$'] if DEBUG else []
)
# Dossier snapshots may include captured prescription photos as base64.
DATA_UPLOAD_MAX_MEMORY_SIZE = 32 * 1024 * 1024
REST_FRAMEWORK = {
    'DEFAULT_AUTHENTICATION_CLASSES': ['accounts.authentication.ActiveJWTAuthentication'],
    'DEFAULT_PERMISSION_CLASSES': ['rest_framework.permissions.IsAuthenticated'],
    'DEFAULT_SCHEMA_CLASS': 'drf_spectacular.openapi.AutoSchema',
    'DEFAULT_PAGINATION_CLASS': 'rest_framework.pagination.PageNumberPagination',
    'PAGE_SIZE': 30,
    'DEFAULT_FILTER_BACKENDS': ['rest_framework.filters.SearchFilter', 'rest_framework.filters.OrderingFilter'],
    'DEFAULT_THROTTLE_CLASSES': ['rest_framework.throttling.AnonRateThrottle', 'rest_framework.throttling.UserRateThrottle'],
    'DEFAULT_THROTTLE_RATES': {'anon': '20/min', 'user': '120/min', 'auth': '10/min', 'ai': '20/hour'},
}
MEDISUIVI_AI_API_KEY = env('MEDISUIVI_AI_API_KEY', default='')
MEDISUIVI_AI_MODEL = env('MEDISUIVI_AI_MODEL', default='')
MEDISUIVI_AI_PROVIDER = env('MEDISUIVI_AI_PROVIDER', default='openai')
GEMINI_API_KEY = env('GEMINI_API_KEY', default='')
GEMINI_MODEL = env('GEMINI_MODEL', default='gemini-3.5-flash-lite')
GEMINI_PHOTO_OCR_ENABLED = env.bool('GEMINI_PHOTO_OCR_ENABLED', default=False)
CLAMAV_HOST = env('CLAMAV_HOST', default='')
CLAMAV_PORT = env.int('CLAMAV_PORT', default=3310)
SIMPLE_JWT = {'ACCESS_TOKEN_LIFETIME': timedelta(minutes=10), 'REFRESH_TOKEN_LIFETIME': timedelta(days=1),
              'ROTATE_REFRESH_TOKENS': True, 'BLACKLIST_AFTER_ROTATION': True,
              'CHECK_REVOKE_TOKEN': True}
SPECTACULAR_SETTINGS = {
    'TITLE': 'MediSuivi API', 'VERSION': '1.0.0', 'SERVE_INCLUDE_SCHEMA': False,
    'ENUM_NAME_OVERRIDES': {'MedicalLanguageEnum': [('fr', 'Français'), ('ar', 'Arabe')],
                          'LanguageCodeEnum': [('fr', 'fr'), ('ar', 'ar')],
                          'HealthHistoryKindEnum': [('allergy', 'Allergie'), ('history', 'Antécédent'),
                                                    ('surgery', 'Chirurgie'), ('other', 'Autre')]},
}
EMAIL_BACKEND = env('EMAIL_BACKEND', default='django.core.mail.backends.smtp.EmailBackend')
EMAIL_HOST = env('EMAIL_HOST', default='')
EMAIL_PORT = env.int('EMAIL_PORT', default=587)
EMAIL_USE_TLS = env.bool('EMAIL_USE_TLS', default=True)
EMAIL_USE_SSL = env.bool('EMAIL_USE_SSL', default=False)
EMAIL_HOST_USER = env('EMAIL_HOST_USER', default='')
EMAIL_HOST_PASSWORD = env('EMAIL_HOST_PASSWORD', default='')
EMAIL_TIMEOUT = 15
DEFAULT_FROM_EMAIL = env('DEFAULT_FROM_EMAIL', default='')
SECURE_CONTENT_TYPE_NOSNIFF = True
SESSION_COOKIE_SECURE = not DEBUG
CSRF_COOKIE_SECURE = not DEBUG
SECURE_SSL_REDIRECT = not DEBUG
SECURE_HSTS_SECONDS = 31536000 if not DEBUG else 0
SECURE_HSTS_INCLUDE_SUBDOMAINS = not DEBUG
SECURE_HSTS_PRELOAD = not DEBUG
