#!/usr/bin/env bash
# Create a fresh project with the framework's own generator, copy one template
# into it, then build and exercise both Compose stacks. Only Docker is needed.
#
#   scripts/smoke-test.sh <Angular|Django|Laravel|NextJs|NodeJs|ReactJs|kong-gateway>
#
#   SMOKE_DIR   parent of the scratch directory (default: a temporary directory)
#   KEEP_WORK   set to 1 to keep the generated project
#
# The run_* functions are called by name at the end of the file.
# shellcheck disable=SC2329
set -Eeuo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
STACK=${1:-}
case "$STACK" in
  Angular | Django | Laravel | NextJs | NodeJs | ReactJs | kong-gateway) ;;
  *)
    echo "usage: $0 <Angular|Django|Laravel|NextJs|NodeJs|ReactJs|kong-gateway>" >&2
    exit 2
    ;;
esac

NAME=$(printf '%s' "$STACK" | tr '[:upper:]' '[:lower:]')
DEV="smoke-$NAME-dev"
PROD="smoke-$NAME-prod"
DB_MODE="smoke-$NAME-db"
CURL="smoke-$NAME-curl"
GENERATOR="smoke-$NAME-generator"
CURL_IMAGE=curlimages/curl:8.17.0
NODE_IMAGE=node:24-alpine

WORK_PARENT=${SMOKE_DIR:-$(mktemp -d)}
mkdir -p "$WORK_PARENT"
WORK=$(mktemp -d "$WORK_PARENT/$NAME.XXXXXX")
APP="$WORK/app"

APP_UID=$(id -u)
APP_GID=$(id -g)
export APP_UID APP_GID
export APP_IMAGE="smoke-$NAME:prod" DEV_IMAGE="smoke-$NAME:dev"
export WEB_IMAGE="smoke-$NAME-proxy:prod"

# Projects started so far, as "project|compose arguments", for logs and cleanup.
STARTED=()

step() { printf '\n==> %s (%ss)\n' "$*" "$SECONDS"; }
fail() {
  echo "FAILED: $*" >&2
  exit 1
}
random_hex() { head -c "${1:-24}" /dev/urandom | od -An -tx1 | tr -d ' \n'; }

compose() {
  local project=$1
  shift
  (cd "$APP" && docker compose -p "$project" "$@")
}

register() {
  local project=$1
  shift
  STARTED+=("$project|$*")
}

cleanup() {
  local status=$? entry project args
  trap - EXIT ERR
  set +e
  for entry in "${STARTED[@]:-}"; do
    [ -n "$entry" ] || continue
    project=${entry%%|*}
    read -r -a args <<<"${entry#*|}"
    if [ "$status" -ne 0 ]; then
      echo "----- $project: containers and logs -----" >&2
      compose "$project" "${args[@]}" ps -a >&2
      compose "$project" "${args[@]}" logs --no-color --tail 100 >&2
    fi
    compose "$project" "${args[@]}" down --volumes --remove-orphans --rmi local --timeout 10 >/dev/null 2>&1
  done
  docker rm -f "$CURL" "$GENERATOR" >/dev/null 2>&1
  docker image rm -f "$APP_IMAGE" "$DEV_IMAGE" "$WEB_IMAGE" >/dev/null 2>&1
  if [ "${KEEP_WORK:-0}" = 1 ]; then
    echo "Kept $WORK"
  else
    # Docker may have created root-owned mount points inside the project.
    docker run --rm --name "$GENERATOR" -v "$WORK_PARENT:/parent" "$NODE_IMAGE" \
      rm -rf "/parent/${WORK##*/}" >/dev/null 2>&1
  fi
  if [ "$status" -eq 0 ]; then
    echo "PASSED: $STACK in ${SECONDS}s"
  else
    echo "FAILED: $STACK after ${SECONDS}s" >&2
  fi
  exit "$status"
}
trap cleanup EXIT
trap 'echo "error on line $LINENO: $BASH_COMMAND" >&2' ERR

# Run a shell command as the current user inside an image, in the scratch directory.
generate() {
  local image=$1 script=$2
  printf 'root:x:0:0::/root:/bin/sh\nhost:x:%s:%s::/tmp:/bin/sh\n' "$APP_UID" "$APP_GID" >"$WORK/users"
  docker run --rm --name "$GENERATOR" --user "$APP_UID:$APP_GID" \
    -v "$WORK/users:/etc/passwd:ro" \
    -e HOME=/tmp -e NG_CLI_ANALYTICS=false -e NEXT_TELEMETRY_DISABLED=1 \
    -v "$WORK:/work" -w /work "$image" sh -ec "$script"
}

install_template() {
  cp -R "$ROOT/$STACK/." "$APP/"
}

http() { docker exec "$CURL" curl -sS --max-time 15 "$@"; }

# Retry until the response (headers and body) contains the text.
expect() {
  local text=$1 response='' attempt
  shift
  for attempt in $(seq 1 "${ATTEMPTS:-30}"); do
    response=$(http -i "$@" 2>&1) || true
    if grep -qiF -- "$text" <<<"$response"; then
      echo "  ok: '$text' from ${!#}"
      return 0
    fi
    [ "$attempt" -eq "${ATTEMPTS:-30}" ] || sleep 2
  done
  printf '%s\n' "$response" | head -40 >&2
  fail "'$text' not found in ${!#}"
}

expect_status() {
  local wanted=$1 got
  shift
  got=$(http -o /dev/null -w '%{http_code}' "$@")
  [ "$got" = "$wanted" ] || fail "expected status $wanted, got $got from ${!#}"
  echo "  ok: status $wanted from ${!#}"
}

expect_non_root() {
  local project=$1 service=$2 uid
  shift 2
  uid=$(compose "$project" "$@" exec -T "$service" id -u)
  [ "$uid" != 0 ] || fail "$service runs as root"
  echo "  ok: $service runs as uid $uid"
}

# In production only the entry point may be published, and only on the loopback.
expect_published_only() {
  local project=$1 entry=$2 line service ports
  while IFS= read -r line; do
    service=${line%% *}
    ports=${line#* }
    case "$ports" in
      *'0.0.0.0:'* | *'[::]:'*) fail "$service is published on every interface: $ports" ;;
      *'127.0.0.1:'*) [ "$service" = "$entry" ] || fail "$service publishes a port: $ports" ;;
    esac
  done < <(docker ps --filter "label=com.docker.compose.project=$project" \
    --format '{{.Label "com.docker.compose.service"}} {{.Ports}}')
  echo "  ok: only $entry is published, on 127.0.0.1"
}

# A production file must refuse to start without its required variables.
expect_required() {
  local variable=$1
  if (unset "$variable" && compose "$PROD" -f compose.prod.yml config -q) >/dev/null 2>&1; then
    fail "compose.prod.yml accepts a missing $variable"
  fi
  echo "  ok: $variable is required in production"
}

up() {
  local project=$1
  shift
  register "$project" "$@"
  compose "$project" "$@" up -d --build --wait --wait-timeout "${WAIT_TIMEOUT:-300}"
}

down() {
  local project=$1
  shift
  compose "$project" "$@" down --volumes --remove-orphans --timeout 10
}

# Parse the files, with placeholders for the variables production requires.
validate() {
  local file name
  for file in "$@"; do
    (
      # The pattern matches a literal dollar sign.
      # shellcheck disable=SC2016
      for name in $(grep -hoE '\$\{[A-Z_]+:\?' "$APP"/compose*.yml | tr -d '${:?' | sort -u || true); do
        export "$name=placeholder"
      done
      compose "$PROD" -f "$file" config -q
    )
    echo "  ok: $file is valid"
  done
}

# First match of an extended regular expression in a response body.
find_in() { http "$2" | grep -oE "$1" | head -n 1; }

# --- checks shared by the two single page applications ----------------------

check_spa_prod() {
  local base="http://127.0.0.1:$WEB_PORT" marker=$1 asset=$2
  expect "$marker" "$base/"
  expect 'Cache-Control: no-cache' "$base/"
  expect "$marker" "$base/some/client/route"
  expect 'Cache-Control: no-cache' "$base/some/client/route"
  expect 'X-Content-Type-Options: nosniff' "$base/"
  expect 'max-age=31536000, immutable' "$base/$asset"
  expect 'X-Content-Type-Options: nosniff' "$base/$asset"
  expect 'Content-Encoding: gzip' -H 'Accept-Encoding: gzip' -o /dev/null -D - "$base/$asset"
  expect 'ok' "$base/healthz"
  expect_status 404 "$base/assets/missing-AAAAAAAA.js"
  expect_non_root "$PROD" web -f compose.prod.yml
  expect_published_only "$PROD" web
}

check_spa_dev() {
  local base="http://127.0.0.1:$WEB_PORT" marker=$1
  up "$DEV" -f compose.yml
  expect "$marker" "$base/"
  sed -i 's|<title>[^<]*</title>|<title>Reloaded title</title>|' "$APP/$2"
  expect 'Reloaded title' "$base/"
  expect_non_root "$DEV" web -f compose.yml
}

run_angular() {
  export WEB_PORT=18081
  step "generate"
  generate "$NODE_IMAGE" 'npx -y @angular/cli@22 new app --defaults --ssr=false --skip-git --package-manager=npm'
  install_template
  validate compose.yml compose.prod.yml
  step "production"
  up "$PROD" -f compose.prod.yml
  local asset
  asset=$(find_in 'main-[A-Z0-9]{8}\.js' "http://127.0.0.1:$WEB_PORT/")
  check_spa_prod '<app-root' "$asset"
  down "$PROD" -f compose.prod.yml
  step "development"
  check_spa_dev '<app-root' src/index.html
}

run_reactjs() {
  export WEB_PORT=18082
  step "generate"
  generate "$NODE_IMAGE" 'npx -y create-vite@9 app --template react-ts --no-interactive --no-immediate
    cd app && npm install --package-lock-only --no-audit --no-fund'
  install_template
  validate compose.yml compose.prod.yml
  step "production"
  up "$PROD" -f compose.prod.yml
  local asset
  asset=$(find_in 'assets/index-[A-Za-z0-9_-]{8}\.js' "http://127.0.0.1:$WEB_PORT/")
  check_spa_prod 'id="root"' "$asset"
  down "$PROD" -f compose.prod.yml
  step "development"
  check_spa_dev 'id="root"' index.html
}

run_nextjs() {
  export WEB_PORT=18083
  local base="http://127.0.0.1:$WEB_PORT" asset
  step "generate"
  generate "$NODE_IMAGE" 'npx -y create-next-app@16 app --yes --ts --app --use-npm --skip-install --disable-git
    cd app && npm install --package-lock-only --no-audit --no-fund
    sed -i "s|/\* config options here \*/|output: \"standalone\",|" next.config.ts
    grep -q standalone next.config.ts'
  install_template
  validate compose.yml compose.prod.yml
  step "production"
  up "$PROD" -f compose.prod.yml
  expect '<title>Create Next App</title>' "$base/"
  asset=$(find_in '/_next/static/[^"\\ ]+\.js' "$base/")
  expect 'immutable' "$base$asset"
  expect '<svg' "$base/next.svg"
  expect_non_root "$PROD" web -f compose.prod.yml
  expect_published_only "$PROD" web
  down "$PROD" -f compose.prod.yml
  step "development"
  up "$DEV" -f compose.yml
  expect '<title>Create Next App</title>' "$base/"
  sed -i 's|Create Next App"|Reloaded title"|' "$APP/app/layout.tsx"
  expect '<title>Reloaded title</title>' "$base/"
  expect_non_root "$DEV" web -f compose.yml
}

check_node_api() {
  local project=$1 base="http://127.0.0.1:$WEB_PORT"
  shift
  expect '"status":"ok"' "$base/healthz"
  expect_status 201 -X POST -d '{"name":"from-api"}' "$base/items"
  expect '"name":"from-api"' "$base/items"
  # The variables are expanded inside the container.
  # shellcheck disable=SC2016
  [ "$(compose "$project" "$@" exec -T db sh -c \
    'mongosh --quiet -u "$MONGO_INITDB_ROOT_USERNAME" -p "$MONGO_INITDB_ROOT_PASSWORD" --authenticationDatabase admin app --eval "db.items.countDocuments({name: \"from-api\"})"')" = 1 ] || fail "the item is not in MongoDB"
  echo "  ok: the item is stored in MongoDB"
  expect_status 202 -X POST -d '{"name":"from-queue"}' "$base/jobs"
  expect '"name":"from-queue","processedBy":"worker"' "$base/items"
  expect_non_root "$project" web "$@"
  expect_non_root "$project" worker "$@"
}

run_nodejs() {
  export WEB_PORT=18084 RABBITMQ_UI_PORT=18672
  step "generate"
  mkdir -p "$APP"
  cp -R "$ROOT/scripts/fixtures/node/." "$APP/"
  generate "$NODE_IMAGE" 'cd app && npm install --package-lock-only --no-audit --no-fund'
  install_template
  validate compose.yml compose.prod.yml

  step "production without the queue"
  MONGO_USER=smoke
  MONGO_PASSWORD=$(random_hex)
  export MONGO_USER MONGO_PASSWORD
  expect_required MONGO_PASSWORD
  up "$PROD" -f compose.prod.yml
  expect '"status":"ok"' "http://127.0.0.1:$WEB_PORT/healthz"

  step "production with the queue"
  export RABBITMQ_USER=smoke
  RABBITMQ_PASSWORD=$(random_hex)
  export RABBITMQ_PASSWORD
  up "$PROD" -f compose.prod.yml --profile queue
  check_node_api "$PROD" -f compose.prod.yml --profile queue
  expect_published_only "$PROD" web
  compose "$PROD" -f compose.prod.yml stop web
  local logs
  logs=$(compose "$PROD" -f compose.prod.yml logs web)
  [[ $logs == *'received SIGTERM'* ]] || fail "SIGTERM not handled"
  echo "  ok: SIGTERM reaches the application"
  down "$PROD" -f compose.prod.yml --profile queue

  step "development"
  unset MONGO_USER MONGO_PASSWORD RABBITMQ_USER RABBITMQ_PASSWORD
  up "$DEV" -f compose.yml --profile queue
  check_node_api "$DEV" -f compose.yml --profile queue
  sed -i 's|status: "ok"|status: "reloaded"|' "$APP/src/server.js"
  expect '"status":"reloaded"' "http://127.0.0.1:$WEB_PORT/healthz"
}

# --- Django -----------------------------------------------------------------

check_django() {
  local project=$1 base=$2 name=$3
  shift 3
  expect '"status": "ok"' "$base/healthz"
  expect_status 201 -X POST "$base/items/$name"
  expect "\"$name\"" "$base/items"
  [ "$(compose "$project" "$@" exec -T db sh -c \
    "psql -U \"\$POSTGRES_USER\" -d \"\$POSTGRES_DB\" -tAc \"select count(*) from smoke_item where name = '$name'\"")" = 1 ] || fail "the item is not in PostgreSQL"
  echo "  ok: the item is stored in PostgreSQL"
  expect '"processed": true' "$base/items/$name"
  expect '"name": "tick"' "$base/items"
  expect_non_root "$project" web "$@"
  expect_non_root "$project" worker "$@"
}

run_django() {
  export WEB_PORT=18085 HTTP_PORT=18086 HTTPS_PORT=18443
  local base="http://127.0.0.1:$WEB_PORT"
  step "generate"
  mkdir -p "$APP"
  generate python:3.14-slim 'python -m venv /tmp/venv
    /tmp/venv/bin/pip install -q --disable-pip-version-check "Django==6.1.4" "celery[redis]==5.7.0" "gunicorn==27.0.1" "psycopg[binary]==3.3.11"
    /tmp/venv/bin/pip freeze > app/requirements.txt
    /tmp/venv/bin/django-admin startproject config app'
  install_template
  cp "$APP/examples/settings_docker.py" "$APP/examples/celery.py" "$APP/examples/health.py" "$APP/config/"
  echo 'from .celery import app as celery_app' >>"$APP/config/__init__.py"
  cp -R "$ROOT/scripts/fixtures/django/smoke" "$APP/smoke"
  cat "$ROOT/scripts/fixtures/django/settings_append.py" >>"$APP/config/settings.py"
  cp "$ROOT/scripts/fixtures/django/urls.py" "$APP/config/urls.py"
  validate compose.yml compose.prod.yml

  step "production"
  DJANGO_SECRET_KEY=$(random_hex 32)
  POSTGRES_USER=smoke
  POSTGRES_DB=smoke
  POSTGRES_PASSWORD=$(random_hex)
  REDIS_PASSWORD=$(random_hex)
  export DJANGO_SECRET_KEY POSTGRES_USER POSTGRES_DB POSTGRES_PASSWORD REDIS_PASSWORD
  export DJANGO_ALLOWED_HOSTS=localhost,127.0.0.1
  expect_required DJANGO_SECRET_KEY
  compose "$PROD" -f compose.prod.yml -f compose.tls.yml config -q
  echo "  ok: compose.tls.yml is valid"
  up "$PROD" -f compose.prod.yml
  check_django "$PROD" "$base" prod -f compose.prod.yml
  expect 'Content-Type: text/css' "$base/static/admin/css/base.css"
  compose "$PROD" -f compose.prod.yml exec -T web sh -c 'echo media-file > media/smoke.txt'
  expect 'media-file' "$base/media/smoke.txt"
  expect_non_root "$PROD" proxy -f compose.prod.yml
  expect_published_only "$PROD" proxy

  step "production with TLS"
  mkdir -p "$APP/certs"
  docker run --rm --name "$GENERATOR" --user "$APP_UID:$APP_GID" -v "$APP/certs:/certs" \
    --entrypoint openssl python:3.14-slim req -x509 -newkey rsa:2048 -nodes -days 1 \
    -subj /CN=localhost -keyout /certs/privkey.pem -out /certs/fullchain.pem 2>/dev/null
  chmod 0644 "$APP/certs/privkey.pem"
  export TLS_BIND=127.0.0.1
  up "$PROD" -f compose.prod.yml -f compose.tls.yml
  expect 'Strict-Transport-Security' -k "https://127.0.0.1:$HTTPS_PORT/healthz"
  expect 'Location: https://127.0.0.1/items' "http://127.0.0.1:$HTTP_PORT/items"
  if http -k --tls-max 1.1 "https://127.0.0.1:$HTTPS_PORT/healthz" >/dev/null 2>&1; then
    fail "TLS 1.1 is accepted"
  fi
  echo "  ok: TLS 1.1 is refused"
  down "$PROD" -f compose.prod.yml -f compose.tls.yml

  step "development"
  unset DJANGO_SECRET_KEY POSTGRES_USER POSTGRES_DB POSTGRES_PASSWORD REDIS_PASSWORD DJANGO_ALLOWED_HOSTS
  up "$DEV" -f compose.yml
  check_django "$DEV" "$base" dev -f compose.yml
  sed -i 's|"status": "ok"|"status": "reloaded"|' "$APP/config/health.py"
  expect '"status": "reloaded"' "$base/healthz"
}

# --- Laravel ----------------------------------------------------------------

check_laravel() {
  local project=$1 name=$2 base="http://127.0.0.1:$WEB_PORT"
  shift 2
  expect '200 OK' "$base/up"
  expect 'Laravel' "$base/"
  expect "\"$name\"" "$base/smoke/add/$name"
  expect "\"$name\"" "$base/smoke/items"
  [ "$(compose "$project" "$@" exec -T db sh -c \
    "MYSQL_PWD=\"\$MYSQL_PASSWORD\" mysql -N -u \"\$MYSQL_USER\" \"\$MYSQL_DATABASE\" -e \"select count(*) from items where name = '$name'\"")" = 1 ] || fail "the item is not in MySQL"
  echo "  ok: the item is stored in MySQL"
  expect 'queued' "$base/smoke/job/$name-job"
  expect "\"$name-job\"" "$base/smoke/items"
  expect '"tick"' "$base/smoke/items"
  expect_non_root "$project" web "$@"
  expect_non_root "$project" worker "$@"
  expect_non_root "$project" proxy "$@"
}

run_laravel() {
  export WEB_PORT=18087 VITE_PORT=5173 PMA_PORT=18088
  local base="http://127.0.0.1:$WEB_PORT" asset
  step "generate"
  generate composer:2 'composer create-project "laravel/laravel:^13.0" app --no-interaction --no-scripts --no-progress'
  generate "$NODE_IMAGE" 'cd app && npm install --package-lock-only --no-audit --no-fund'
  cp "$ROOT/scripts/fixtures/laravel/web.php" "$ROOT/scripts/fixtures/laravel/console.php" "$APP/routes/"
  cp "$ROOT/scripts/fixtures/laravel/create_items_table.php" "$APP/database/migrations/2026_01_01_000000_create_items_table.php"
  mkdir -p "$APP/app/Jobs"
  cp "$ROOT/scripts/fixtures/laravel/StoreItem.php" "$APP/app/Jobs/"
  install_template
  validate compose.yml compose.prod.yml

  step "production"
  APP_KEY="base64:$(head -c 32 /dev/urandom | base64)"
  DB_DATABASE=smoke
  DB_USERNAME=smoke
  DB_PASSWORD=$(random_hex)
  MYSQL_ROOT_PASSWORD=$(random_hex)
  REDIS_PASSWORD=$(random_hex)
  export APP_KEY DB_DATABASE DB_USERNAME DB_PASSWORD MYSQL_ROOT_PASSWORD REDIS_PASSWORD
  export APP_URL="$base"
  expect_required APP_KEY
  up "$PROD" -f compose.prod.yml
  check_laravel "$PROD" prod -f compose.prod.yml
  asset=$(find_in 'build/assets/[A-Za-z0-9_-]+\.css' "$base/")
  expect 'immutable' "$base/$asset"
  compose "$PROD" -f compose.prod.yml exec -T web sh -c 'echo public-upload > storage/app/public/smoke.txt'
  expect 'public-upload' "$base/storage/smoke.txt"
  compose "$PROD" -f compose.prod.yml exec -T web php -r 'exit(ini_get("opcache.validate_timestamps") ? 1 : 0);' ||
    fail "opcache still checks timestamps"
  echo "  ok: opcache production settings"
  expect_published_only "$PROD" proxy
  down "$PROD" -f compose.prod.yml

  step "development"
  unset DB_DATABASE DB_USERNAME DB_PASSWORD MYSQL_ROOT_PASSWORD REDIS_PASSWORD APP_URL
  up "$DEV" -f compose.yml
  check_laravel "$DEV" dev -f compose.yml
  expect '@vite/client' "$base/"
  expect 'import' "http://127.0.0.1:$VITE_PORT/@vite/client"
  expect 'phpMyAdmin' "http://127.0.0.1:$PMA_PORT/"
  sed -i "s|'queued'|'reloaded'|" "$APP/routes/web.php"
  expect 'reloaded' "$base/smoke/job/again"
}

# --- Kong -------------------------------------------------------------------

check_kong_proxy() {
  local base="http://127.0.0.1:$WEB_PORT" codes
  expect '"upstream":"demo"' "$base/demo"
  expect 'X-Request-ID' "$base/demo"
  expect 'Access-Control-Allow-Origin' -X OPTIONS -H 'Origin: https://app.example.com' \
    -H 'Access-Control-Request-Method: GET' "$base/demo"
  # One fast burst. The limit counts in fixed one-minute windows, so 130 requests
  # put more than 60 into one window even when the burst crosses a boundary.
  codes=$(http -o /dev/null -w '%{http_code}\n' "$base/demo?burst=[1-130]")
  [[ $codes == *429* ]] || fail "rate limiting never answered 429"
  echo "  ok: rate limiting answers 429"
}

run_kong_gateway() {
  export WEB_PORT=18089 ADMIN_PORT=18001 MANAGER_PORT=18002 STATUS_PORT=18100
  local admin="http://127.0.0.1:$ADMIN_PORT"
  mkdir -p "$APP"
  install_template
  validate compose.yml compose.prod.yml compose.db.yml

  step "production (DB-less)"
  up "$PROD" -f compose.prod.yml
  check_kong_proxy
  expect_non_root "$PROD" proxy -f compose.prod.yml
  expect_published_only "$PROD" proxy
  down "$PROD" -f compose.prod.yml

  step "development (DB-less)"
  up "$DEV" -f compose.yml
  expect '"database":"off"' "$admin/"
  expect 'kong_' "$admin/metrics"
  expect '200 OK' "http://127.0.0.1:$STATUS_PORT/metrics"
  expect 'Kong Manager' "http://127.0.0.1:$MANAGER_PORT/"
  check_kong_proxy
  expect_published_on_loopback "$DEV"
  down "$DEV" -f compose.yml

  step "Postgres mode"
  up "$DB_MODE" -f compose.db.yml
  expect '"database":"postgres"' "$admin/"
  expect_status 201 -X POST "$admin/services" -d name=smoke -d url=http://upstream:8080
  expect_status 201 -X POST "$admin/services/smoke/routes" -d name=smoke -d 'paths[]=/smoke'
  expect '"upstream":"demo"' "http://127.0.0.1:$WEB_PORT/smoke"
  compose "$DB_MODE" -f compose.db.yml cp kong.yml proxy:/tmp/kong.yml
  compose "$DB_MODE" -f compose.db.yml exec -T proxy kong config db_import /tmp/kong.yml
  compose "$DB_MODE" -f compose.db.yml restart proxy
  expect '"upstream":"demo"' "http://127.0.0.1:$WEB_PORT/demo"
  expect_published_on_loopback "$DB_MODE"
}

expect_published_on_loopback() {
  local ports
  ports=$(docker ps --filter "label=com.docker.compose.project=$1" --format '{{.Ports}}')
  if [[ $ports == *'0.0.0.0:'* || $ports == *'[::]:'* ]]; then
    fail "a port of $1 is published on every interface"
  fi
  echo "  ok: every port is bound to 127.0.0.1"
}

docker run -d --name "$CURL" --network host --entrypoint sleep "$CURL_IMAGE" 3600 >/dev/null
# `exit` on the same line: bash never reads past it.
"run_${NAME//-/_}"; exit
