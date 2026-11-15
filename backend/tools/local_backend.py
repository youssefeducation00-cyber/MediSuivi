"""Persistent Windows development PostgreSQL; never touches the test clusters."""
import argparse
import json
from pathlib import Path
import secrets
import subprocess
import sys
import time
import urllib.error
import urllib.request

ROOT = Path(__file__).resolve().parents[1]
LOCAL = ROOT / '.local'
DATA = LOCAL / 'postgres'
BIN = ROOT / '.tools' / 'pgsql' / 'bin'
PORT = 55432


def api_ready():
    try:
        with urllib.request.urlopen('http://127.0.0.1:8000/api/docs/', timeout=2) as response:
            return response.status == 200
    except (OSError, urllib.error.URLError):
        return False


def prepare():
    start()
    subprocess.run([sys.executable, 'manage.py', 'migrate', '--noinput'], cwd=ROOT, check=True)
    subprocess.run([sys.executable, 'manage.py', 'check'], cwd=ROOT, check=True)


def up():
    prepare()
    if api_ready():
        print('Django already responds on http://127.0.0.1:8000/api/docs/.')
        return
    with (LOCAL / 'django.stdout.log').open('a', encoding='utf-8') as stdout, \
            (LOCAL / 'django.stderr.log').open('a', encoding='utf-8') as stderr:
        process = subprocess.Popen(
            [sys.executable, 'manage.py', 'runserver', '127.0.0.1:8000', '--noreload'],
            cwd=ROOT, stdin=subprocess.DEVNULL, stdout=stdout, stderr=stderr,
            creationflags=subprocess.CREATE_NO_WINDOW | subprocess.CREATE_NEW_PROCESS_GROUP)
    for _ in range(30):
        if process.poll() is not None:
            raise RuntimeError('Django failed to start; see .local/django.stderr.log.')
        if api_ready():
            print('Backend ready: http://127.0.0.1:8000/api/docs/. Logs: .local/django.*.log')
            return
        time.sleep(0.5)
    raise RuntimeError('Django startup timed out; see .local/django.stderr.log.')


def run(args, *, env=None, check=True):
    # Redirect inherited handles so pg_ctl's background process cannot hold pipes open.
    with (LOCAL / 'commands.log').open('w+', encoding='utf-8') as output:
        result = subprocess.run([str(a) for a in args], cwd=ROOT, env=env,
                                stdout=output, stderr=subprocess.STDOUT,
                                creationflags=subprocess.CREATE_NO_WINDOW)
        if check and result.returncode:
            output.seek(0)
            print(output.read())
            raise RuntimeError('Command failed; see .local/commands.log')
    return result.returncode


def running():
    return DATA.exists() and run([BIN / 'pg_ctl.exe', '-D', DATA, 'status'], check=False) == 0


def start():
    if not (DATA / 'PG_VERSION').exists():
        raise RuntimeError('Run setup first.')
    if not running():
        run([BIN / 'pg_ctl.exe', '-D', DATA, '-l', LOCAL / 'postgres.log',
             '-o', f'-h 127.0.0.1 -p {PORT}', '-w', 'start'])
    print(f'PostgreSQL ready on 127.0.0.1:{PORT}.')


def setup():
    credentials = LOCAL / 'database.json'
    env_path = ROOT / '.env'
    if env_path.exists() and not credentials.exists():
        raise RuntimeError('Existing .env preserved. Configure its database manually.')
    if not credentials.exists():
        credentials.write_text(json.dumps({'admin': secrets.token_urlsafe(36),
                                           'app': secrets.token_urlsafe(36)}), encoding='utf-8')
    passwords = json.loads(credentials.read_text(encoding='utf-8'))
    if not (DATA / 'PG_VERSION').exists():
        password_file = LOCAL / 'init-password'
        try:
            password_file.write_text(passwords['admin'], encoding='utf-8')
            run([BIN / 'initdb.exe', '-D', DATA, '-U', 'medisuivi_local_admin',
                 '--pwfile', password_file, '--auth=scram-sha-256',
                 '--encoding=UTF8', '--locale=C'])
        finally:
            password_file.unlink(missing_ok=True)
    start()
    import psycopg
    from psycopg import sql
    with psycopg.connect(host='127.0.0.1', port=PORT, dbname='postgres',
                          user='medisuivi_local_admin', password=passwords['admin'],
                          autocommit=True) as connection:
        if not connection.execute("SELECT 1 FROM pg_roles WHERE rolname = 'medisuivi'").fetchone():
            connection.execute(sql.SQL('CREATE ROLE medisuivi LOGIN PASSWORD {} NOSUPERUSER NOCREATEDB NOCREATEROLE').format(sql.Literal(passwords['app'])))
        if not connection.execute("SELECT 1 FROM pg_database WHERE datname = 'medisuivi'").fetchone():
            connection.execute('CREATE DATABASE medisuivi OWNER medisuivi')
    if not env_path.exists():
        content = (ROOT / '.env.example').read_text(encoding='utf-8')
        replacements = {
            'DJANGO_SECRET_KEY=': 'DJANGO_SECRET_KEY=' + secrets.token_urlsafe(48),
            'DATABASE_URL=postgresql://medisuivi:YOUR_PASSWORD@127.0.0.1:5432/medisuivi':
                f"DATABASE_URL=postgresql://medisuivi:{passwords['app']}@127.0.0.1:{PORT}/medisuivi",
            'EMAIL_BACKEND=django.core.mail.backends.smtp.EmailBackend':
                'EMAIL_BACKEND=django.core.mail.backends.console.EmailBackend',
            'DEFAULT_FROM_EMAIL=': 'DEFAULT_FROM_EMAIL=dev@medisuivi.local',
            'POSTGRES_PASSWORD=': 'POSTGRES_PASSWORD=' + passwords['app'],
            'POSTGRES_PORT=5432': f'POSTGRES_PORT={PORT}',
        }
        content = '\n'.join(replacements.get(line, line) for line in content.splitlines()) + '\n'
        env_path.write_text(content, encoding='utf-8')
    # Django reads .env itself; credentials never appear on the command line.
    subprocess.run([sys.executable, 'manage.py', 'migrate', '--noinput'], cwd=ROOT, check=True)
    subprocess.run([sys.executable, 'manage.py', 'check'], cwd=ROOT, check=True)
    print('Local backend configured. No user accounts created. Emails: console only.')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=['setup', 'start', 'stop', 'status', 'serve', 'up'])
    args = parser.parse_args()
    if sys.platform != 'win32' or not (BIN / 'pg_ctl.exe').exists():
        parser.error('Requires Windows and PostgreSQL binaries in backend/.tools/pgsql/bin; see README.')
    LOCAL.mkdir(exist_ok=True)
    if args.action == 'setup':
        setup()
    elif args.action == 'start':
        start()
    elif args.action == 'stop':
        if running():
            run([BIN / 'pg_ctl.exe', '-D', DATA, '-m', 'fast', '-w', 'stop'])
        print('PostgreSQL stopped. Data preserved.')
    elif args.action == 'status':
        print('PostgreSQL running.' if running() else 'PostgreSQL stopped.')
        print('Django responding on port 8000.' if api_ready() else 'Django not responding on port 8000.')
    elif args.action == 'up':
        up()
    elif args.action == 'serve':
        prepare()
        subprocess.run([sys.executable, 'manage.py', 'runserver', '127.0.0.1:8000', '--noreload'],
                       cwd=ROOT, check=True)


if __name__ == '__main__':
    main()
