"""Run migrations and tests on an isolated, temporary Windows PostgreSQL cluster.

Downloads official EDB binaries into .tools, never installs a Windows service.
No production DB is accessed. The temporary cluster is stopped on exit.
"""
import os
from pathlib import Path
import secrets
import socket
import subprocess
import sys
import urllib.request
import uuid
import zipfile

ROOT = Path(__file__).resolve().parents[1]
TOOLS = ROOT / '.tools'
URL = 'https://get.enterprisedb.com/postgresql/postgresql-17.11-1-windows-x64-binaries.zip'


def run(command, **kwargs):
    # pg_ctl on Windows leaves inherited pipe handles in its child server.
    # A file avoids waiting for that long-lived process to close stdout.
    log = TOOLS / f'command-{uuid.uuid4().hex}.log'
    with log.open('w+', encoding='utf-8', errors='replace') as output:
        result = subprocess.run([str(arg) for arg in command], stdout=output, stderr=subprocess.STDOUT,
                                creationflags=subprocess.CREATE_NO_WINDOW, **kwargs)
        output.seek(0)
        print(output.read(), flush=True)
    result.check_returncode()
    return result


def main():
    if hasattr(sys.stdout, 'reconfigure'):
        sys.stdout.reconfigure(encoding='utf-8', errors='replace')
    if sys.platform != 'win32':
        raise SystemExit('Windows only. Use compose.yaml on other platforms.')
    TOOLS.mkdir(exist_ok=True)
    binaries = TOOLS / 'pgsql' / 'bin'
    if not (binaries / 'initdb.exe').exists():
        archive = TOOLS / 'postgresql.zip'
        print('Downloading PostgreSQL binaries from EDB...', flush=True)
        urllib.request.urlretrieve(URL, archive)
        print('Extracting PostgreSQL runtime...', flush=True)
        with zipfile.ZipFile(archive) as bundle:
            for entry in bundle.infolist():
                if entry.filename.startswith(('pgsql/bin/', 'pgsql/lib/', 'pgsql/share/')):
                    target = (TOOLS / entry.filename).resolve()
                    if not target.is_relative_to(TOOLS.resolve()):
                        raise ValueError('Unsafe archive path')
                    bundle.extract(entry, TOOLS)
    cluster = TOOLS / f'test-cluster-{uuid.uuid4().hex}'
    password = secrets.token_urlsafe(36)
    password_file = TOOLS / f'pw-{uuid.uuid4().hex}.txt'
    password_file.write_text(password, encoding='utf-8')
    env = os.environ.copy()
    env['PYTHONUTF8'] = '1'
    env['PYTHONIOENCODING'] = 'utf-8'
    env['PATH'] = str(binaries) + os.pathsep + env.get('PATH', '')
    env['PGPASSWORD'] = password
    env['DJANGO_SECRET_KEY'] = secrets.token_urlsafe(48)
    env['DJANGO_DEBUG'] = 'True'
    env['DATABASE_SSL_REQUIRE'] = 'False'
    with socket.socket() as sock:
        sock.bind(('127.0.0.1', 0))
        port = sock.getsockname()[1]
    env['DATABASE_URL'] = f'postgresql://medisuivi_test:{password}@127.0.0.1:{port}/medisuivi_test'
    started = False
    try:
        run([binaries / 'initdb.exe', '-D', cluster, '-U', 'medisuivi_test', '--pwfile', password_file,
             '--auth=scram-sha-256', '--encoding=UTF8', '--locale=C'], env=env)
        password_file.unlink()
        run([binaries / 'pg_ctl.exe', '-D', cluster, '-l', str(cluster) + '.log',
             '-o', f'-h 127.0.0.1 -p {port}', '-w', 'start'], env=env)
        started = True
        run([binaries / 'createdb.exe', '-h', '127.0.0.1', '-p', port, '-U', 'medisuivi_test', 'medisuivi_test'], env=env)
        print('Applying migrations to isolated PostgreSQL...', flush=True)
        run([sys.executable, ROOT / 'manage.py', 'migrate', '--noinput'], env=env, cwd=ROOT)
        print('Running PostgreSQL tests...', flush=True)
        run([sys.executable, ROOT / 'manage.py', 'test', 'tests', '--settings=config.postgres_test_settings', '--verbosity=1'], env=env, cwd=ROOT)
    finally:
        if password_file.exists():
            password_file.unlink()
        if started:
            run([binaries / 'pg_ctl.exe', '-D', cluster, '-m', 'fast', '-w', 'stop'], env=env)


if __name__ == '__main__':
    main()
