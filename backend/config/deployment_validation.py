from urllib.parse import urlsplit
from django.core.exceptions import ImproperlyConfigured


def validate_production(*, debug, secret_key, hosts, origins, csrf_origins,
                        email_backend, email_host, from_email, cache_url):
    errors = []
    if debug:
        errors.append('DJANGO_DEBUG must be False')
    if len(secret_key) < 50 or len(set(secret_key)) < 5 or secret_key.startswith('django-insecure-'):
        errors.append('DJANGO_SECRET_KEY must be a random secret of at least 50 characters')
    if not hosts or any(h in ('*', 'localhost', '127.0.0.1', '[::1]') or h.startswith('.') for h in hosts):
        errors.append('DJANGO_ALLOWED_HOSTS must contain explicit public hosts')
    for origin in [*origins, *csrf_origins]:
        parsed = urlsplit(origin)
        if (parsed.scheme != 'https' or not parsed.hostname or parsed.username
                or parsed.password or parsed.path or parsed.query or parsed.fragment
                or '*' in origin):
            errors.append('CORS/CSRF origins must be explicit HTTPS origins without paths')
    if email_backend != 'django.core.mail.backends.smtp.EmailBackend' or not email_host or not from_email:
        errors.append('Real SMTP and DEFAULT_FROM_EMAIL must be configured')
    parsed_cache = urlsplit(cache_url)
    if parsed_cache.scheme not in ('redis', 'rediss') or not parsed_cache.hostname:
        errors.append('CACHE_URL must configure a shared Redis cache')
    if errors:
        raise ImproperlyConfigured('; '.join(errors))

