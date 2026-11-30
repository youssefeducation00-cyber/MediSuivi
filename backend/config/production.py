"""Fail-closed deployment settings. The API must only be reachable via its proxy."""
from .deployment_validation import validate_production
from django.core.exceptions import ImproperlyConfigured
from .settings import *  # noqa: F403

CSRF_TRUSTED_ORIGINS = env.list('CSRF_TRUSTED_ORIGINS', default=[])
CACHE_URL = env('CACHE_URL', default='')
validate_production(
    debug=DEBUG, secret_key=SECRET_KEY, hosts=ALLOWED_HOSTS,
    origins=CORS_ALLOWED_ORIGINS, csrf_origins=CSRF_TRUSTED_ORIGINS,
    email_backend=EMAIL_BACKEND, email_host=EMAIL_HOST,
    from_email=DEFAULT_FROM_EMAIL, cache_url=CACHE_URL,
)
if not CLAMAV_HOST:
    raise ImproperlyConfigured('CLAMAV_HOST must configure a private upload scanner')
if EMAIL_USE_TLS == EMAIL_USE_SSL:
    raise ImproperlyConfigured('SMTP requires exactly one of EMAIL_USE_TLS or EMAIL_USE_SSL')
if (env.bool('DATABASE_SSL_REQUIRE', default=True)
        and DATABASES['default']['OPTIONS'].get('sslmode') != 'verify-full'):
    raise ImproperlyConfigured('Remote PostgreSQL TLS must use verify-full')
CACHES = {'default': {
    'BACKEND': 'django.core.cache.backends.redis.RedisCache',
    'LOCATION': CACHE_URL,
    'KEY_PREFIX': 'medisuivi',
    'OPTIONS': {'socket_connect_timeout': 3, 'socket_timeout': 3},
}}
# The supplied proxy overwrites this header; never publish the API port itself.
SECURE_PROXY_SSL_HEADER = ('HTTP_X_FORWARDED_PROTO', 'https')
SECURE_REFERRER_POLICY = 'same-origin'
SESSION_COOKIE_HTTPONLY = True
SESSION_COOKIE_SAMESITE = 'Lax'
CSRF_COOKIE_SAMESITE = 'Lax'
X_FRAME_OPTIONS = 'DENY'
# Throttles use the immediate peer set by the proxy, not client-supplied XFF.
REST_FRAMEWORK = {**REST_FRAMEWORK, 'NUM_PROXIES': 0}
LOGGING = {
    'version': 1, 'disable_existing_loggers': False,
    'handlers': {'console': {'class': 'logging.StreamHandler'}},
    'root': {'handlers': ['console'], 'level': 'WARNING'},
    'loggers': {'django.security': {'handlers': ['console'], 'level': 'WARNING', 'propagate': False}},
}
