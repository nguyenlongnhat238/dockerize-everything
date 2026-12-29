# Node.js API with Docker

An HTTP API with MongoDB, and an optional worker with RabbitMQ.

## Your project needs

- `package.json` and a committed `package-lock.json`
- `src/server.js`, listening on `0.0.0.0:$PORT` and answering `GET /healthz`
- `src/worker.js`, only for the queue
- reading from the environment `MONGODB_URI`, `MONGO_USER` and `MONGO_PASSWORD`, and for the queue
  `RABBITMQ_HOST`, `RABBITMQ_USER` and `RABBITMQ_PASSWORD`; the accounts are separate from the
  address so that a password may contain any character
- closing the server on `SIGTERM`, so that deployments do not cut requests

For other entry points change `CMD` in the `Dockerfile` and `command` in the Compose files.
`scripts/fixtures/node` in the repository is a small example that meets these points.

## Use it

Copy this folder's content into your project root. Keep your own `README.md`, and merge
`.env.example` and `.dockerignore` if you already have them.

```bash
docker compose up --build                    # http://localhost:3000
docker compose --profile queue up --build    # with RabbitMQ and the worker
```

On Linux, if your user ID is not 1000, run `export APP_UID=$(id -u) APP_GID=$(id -g)` first.

Production:

```bash
cp .env.example .env     # set MONGO_USER and MONGO_PASSWORD
docker compose -f compose.prod.yml up -d --build --wait
# with the queue: set RABBITMQ_USER and RABBITMQ_PASSWORD, then add --profile queue
```

## Variables

| Variable | Default | Meaning |
|---|---|---|
| `MONGO_USER`, `MONGO_PASSWORD` | `dev`, required in production | MongoDB account |
| `MONGO_DATABASE` | `app` | Database name |
| `RABBITMQ_USER`, `RABBITMQ_PASSWORD` | `dev`, needed for the queue | RabbitMQ account |
| `WEB_PORT` | `3000` | Port on `127.0.0.1` |
| `RABBITMQ_UI_PORT` | `15672` | RabbitMQ console, development only |
| `APP_UID`, `APP_GID` | `1000` | Owner of files written in development |
| `APP_IMAGE` | `node-app:latest` | Production image name |

## Notes

- The database account is created the first time the volume is initialised. Changing the
  variables later does not change it.
- The API connects as the MongoDB root user. Create a user limited to the database before
  storing real data.
- The application containers run as a non-root user on a read-only filesystem; `/tmp` is
  writable.
- `node_modules` lives in the container. After changing dependencies run
  `docker compose up --build --renew-anon-volumes`.
