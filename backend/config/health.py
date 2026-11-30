"""Minimal probes: no configuration, credentials or exception details exposed."""
import logging
import secrets
from django.core.cache import cache
from django.db import connection
from django.db.migrations.executor import MigrationExecutor
from django.http import JsonResponse
from django.views.decorators.http import require_GET
from medical.file_security import check_scanner

logger = logging.getLogger(__name__)


@require_GET
def live(request):
    response = JsonResponse({'status': 'ok'})
    response['Cache-Control'] = 'no-store'
    return response


@require_GET
def ready(request):
    try:
        check_scanner()
        with connection.cursor() as cursor:
            cursor.execute('SELECT 1')
            if cursor.fetchone() != (1,):
                raise RuntimeError('database check failed')
        executor = MigrationExecutor(connection)
        if executor.migration_plan(executor.loader.graph.leaf_nodes()):
            raise RuntimeError('pending migrations')
        key = f'health:{secrets.token_hex(16)}'
        try:
            cache.set(key, 'ok', timeout=10)
            if cache.get(key) != 'ok':
                raise RuntimeError('cache check failed')
        finally:
            cache.delete(key)
    except Exception:
        # Intentionally avoid logging exceptions which can contain connection URLs.
        logger.warning('Readiness dependency check failed')
        return JsonResponse({'status': 'unavailable'}, status=503, headers={'Cache-Control': 'no-store'})
    return JsonResponse({'status': 'ok'}, headers={'Cache-Control': 'no-store'})
