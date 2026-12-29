# syntax=docker/dockerfile:1
# One image for web, worker and beat; a second one (`proxy`) with the static files.
# DJANGO_PROJECT is the package that holds settings_docker.py, wsgi.py and celery.py.
ARG PYTHON_VERSION=3.14
ARG NGINX_VERSION=1.30
ARG DJANGO_PROJECT=config

# ---- dependencies (cached until requirements.txt changes) ----
FROM python:${PYTHON_VERSION}-slim AS deps
ENV PIP_DISABLE_PIP_VERSION_CHECK=1
RUN python -m venv /opt/venv
COPY requirements.txt /tmp/requirements.txt
RUN --mount=type=cache,target=/root/.cache/pip /opt/venv/bin/pip install -r /tmp/requirements.txt

# ---- shared runtime ----
FROM python:${PYTHON_VERSION}-slim AS runtime
ARG DJANGO_PROJECT
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 PATH="/opt/venv/bin:$PATH" \
    DJANGO_PROJECT=${DJANGO_PROJECT} DJANGO_SETTINGS_MODULE=${DJANGO_PROJECT}.settings_docker \
    HOME=/tmp
RUN useradd --uid 1000 --no-create-home --shell /usr/sbin/nologin app
COPY --from=deps /opt/venv /opt/venv
WORKDIR /app
EXPOSE 8000
HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 \
    CMD ["python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/healthz', timeout=3)"]

# ---- development: `docker compose up` ----
FROM runtime AS dev
USER 1000
CMD ["python", "manage.py", "runserver", "0.0.0.0:8000"]

# ---- application code and collected static files ----
FROM runtime AS build
COPY . .
# collectstatic only needs the settings to import: the key is random and discarded.
RUN DJANGO_SECRET_KEY="$(python -c 'import secrets; print(secrets.token_hex(32))')" \
    python manage.py collectstatic --noinput \
    && mkdir -p media

# ---- reverse proxy with the static files ----
FROM nginxinc/nginx-unprivileged:${NGINX_VERSION}-alpine AS proxy
COPY nginx/default.conf /etc/nginx/conf.d/default.conf
COPY nginx/proxy.conf /etc/nginx/snippets/proxy.conf
COPY --from=build /app/staticfiles /srv/static
# The unprivileged "nginx" user of the base image.
USER 101
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
    CMD ["wget", "-q", "-O", "/dev/null", "http://127.0.0.1:8080/nginx-health"]

# ---- production (default target) ----
FROM runtime AS production
COPY --from=build /app /app
# Only the upload directory belongs to the application user.
RUN chown app:app media
USER 1000
CMD ["sh", "-c", "exec gunicorn \"$DJANGO_PROJECT.wsgi:application\" --bind 0.0.0.0:8000 --workers \"${WEB_CONCURRENCY:-2}\" --worker-tmp-dir /dev/shm --access-logfile -"]
