# Kong Gateway with Docker

The official image. There is no `Dockerfile` or `.dockerignore` because nothing is built.

## Use it

```bash
docker compose up -d --wait                       # DB-less, configured by kong.yml
curl -i http://localhost:8000/demo
docker compose exec proxy kong reload             # after editing kong.yml
```

| Port on `127.0.0.1` | What |
|---|---|
| `8000` | Proxy |
| `8001` | Admin API (development and database mode) |
| `8002` | Kong Manager (development and database mode) |
| `8100` | Status and `/metrics` (development) |

`kong.yml` defines a demo service on `/demo` with these global plugins: `rate-limiting`
(60 per minute), `cors`, `correlation-id` (`X-Request-ID`) and `prometheus`. Replace the
`upstream` service and `upstream.conf` with your own, and set your own CORS origins.

## Production

```bash
docker compose -f compose.prod.yml up -d --wait
```

DB-less, read-only filesystem, only the proxy is published, on `127.0.0.1`. The Admin API
listens inside the container only. Put a load balancer that terminates TLS in front.

## PostgreSQL mode

```bash
export KONG_PG_PASSWORD="$(openssl rand -hex 24)"
docker compose -f compose.db.yml up -d --wait
```

The `migrations` service prepares the schema, then Kong starts. Configure it with the Admin API
or Kong Manager, or load the sample once:

```bash
docker compose -f compose.db.yml cp kong.yml proxy:/tmp/kong.yml
docker compose -f compose.db.yml exec proxy kong config db_import /tmp/kong.yml
# The import writes to the database directly; a running node only sees it after a restart.
docker compose -f compose.db.yml restart proxy
```

The Admin API has no authentication: never publish it on another interface.

## Variables

| Variable | Default | Meaning |
|---|---|---|
| `WEB_PORT`, `ADMIN_PORT`, `MANAGER_PORT`, `STATUS_PORT` | `8000`, `8001`, `8002`, `8100` | Host ports |
| `KONG_WORKERS` | `2` | Production nginx workers |
| `KONG_PG_DATABASE`, `KONG_PG_USER`, `KONG_PG_PASSWORD` | `kong`, `kong`, `dev` | Database mode |
