# Django with Docker

Gunicorn, a Celery worker and beat, PostgreSQL, Redis, and nginx for static and media files.

## Your project needs

- `manage.py` at the root and the settings package (`config` by default, see `DJANGO_PROJECT`)
- `requirements.txt` with every version pinned (`pip freeze` or `pip-compile`), including
  `Django`, `gunicorn`, `psycopg[binary]` and `celery[redis]`
- the three files from `examples/`

## Use it

Copy this folder's content into your project root. Keep your own `README.md`, and merge
`.env.example` and `.dockerignore` if you already have them. Then, with `config` as your
settings package:

```bash
cp examples/settings_docker.py examples/celery.py examples/health.py config/
echo 'from .celery import app as celery_app' >> config/__init__.py
```

- `settings_docker.py` imports your `settings.py` and overrides what comes from the
  environment: secret key, hosts, database, broker, static and media paths, logging.
- `celery.py` creates the Celery application and finds the `tasks.py` of each app.
- `health.py` answers `/healthz` after a query to the database.

```bash
docker compose up --build        # http://localhost:8000
docker compose run --rm web python manage.py createsuperuser
```

On Linux, if your user ID is not 1000, run `export APP_UID=$(id -u) APP_GID=$(id -g)` first.

## Production

```bash
cp .env.example .env     # set the required values
docker compose -f compose.prod.yml up -d --build --wait
```

The `proxy` service listens on `127.0.0.1:8000`; put your TLS proxy or load balancer in front.

To terminate TLS in the bundled nginx instead, put `fullchain.pem` and `privkey.pem` in
`certs/` and run:

```bash
docker compose -f compose.prod.yml -f compose.tls.yml up -d --build --wait
```

It publishes ports 80 and 443 on every interface, redirects to HTTPS, accepts TLS 1.2 and 1.3
and sends HSTS. nginx runs as UID 101, which must be able to read both files. Keep `certs/`
out of git. After a renewal run
`docker compose -f compose.prod.yml -f compose.tls.yml exec proxy nginx -s reload`, and set
`DJANGO_CSRF_TRUSTED_ORIGINS=https://example.com`.

## Variables

| Variable | Default | Meaning |
|---|---|---|
| `DJANGO_PROJECT` | `config` | Settings package |
| `DJANGO_SECRET_KEY` | required in production | Django secret key |
| `DJANGO_ALLOWED_HOSTS` | `localhost,127.0.0.1` in development, required in production | Comma separated |
| `DJANGO_CSRF_TRUSTED_ORIGINS` | empty | Comma separated origins |
| `POSTGRES_DB`, `POSTGRES_USER`, `POSTGRES_PASSWORD` | required in production | Database |
| `REDIS_PASSWORD` | required in production | Redis |
| `WEB_PORT` | `8000` | Port on `127.0.0.1` |
| `WEB_CONCURRENCY`, `CELERY_CONCURRENCY` | `2` | Processes |
| `TLS_BIND`, `HTTP_PORT`, `HTTPS_PORT` | `0.0.0.0`, `80`, `443` | `compose.tls.yml` only |
| `APP_UID`, `APP_GID` | `1000` | Development only |
| `APP_IMAGE`, `WEB_IMAGE` | `django-app:latest`, `django-app-proxy:latest` | Production image names |

## Notes

- Only the `migrate` service applies migrations; the others wait for it.
- Run one `beat` only. It keeps its schedule in `/tmp`; for schedules stored in the database
  use `django-celery-beat`.
- `worker` and `beat` do not reload: `docker compose restart worker beat`.
- After changing `requirements.txt` run `docker compose up --build`.
- Uploads are in the `media` volume and are public under `/media/`. Back it up together with
  `db_data`.
- `beat` and `migrate` have no health check.
