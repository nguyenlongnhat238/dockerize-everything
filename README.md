# Dockerize Everything

[![CI](https://github.com/nguyenlongnhat238/dockerize-everything/actions/workflows/ci.yml/badge.svg)](https://github.com/nguyenlongnhat238/dockerize-everything/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

Docker setups for existing projects: copy the content of a folder into your project root and run
Docker Compose. Each one has a development stack with live reload and a production stack.

## Stacks

Ports are the defaults on `127.0.0.1`.

| Folder | Services | Development | Production |
|---|---|---|---|
| [Angular](Angular) | web (nginx in production) | 4200 | 8080 |
| [ReactJs](ReactJs) | web (nginx in production) | 5173 | 8080 |
| [NextJs](NextJs) | web | 3000 | 3000 |
| [NodeJs](NodeJs) | web, MongoDB; worker and RabbitMQ with the `queue` profile | 3000, 15672 | 3000 |
| [Django](Django) | proxy, web, worker, beat, migrate, PostgreSQL, Redis | 8000 | 8000, or 80 and 443 with TLS |
| [Laravel](Laravel) | proxy, web, worker, scheduler, migrate, MySQL, Redis; Vite and phpMyAdmin in development | 8000, 5173, 8081 | 8000 |
| [kong-gateway](kong-gateway) | proxy, demo upstream; PostgreSQL in database mode | 8000, 8001, 8002, 8100 | 8000 |

Node 24, Python 3.14, PHP 8.5, nginx 1.30, PostgreSQL 18, MySQL 8.4, MongoDB 8, Redis 8,
RabbitMQ 4, Kong 3.9.

## Quick start

You need Docker with Compose 2.24 or newer.

```bash
git clone https://github.com/nguyenlongnhat238/dockerize-everything.git
cp -R dockerize-everything/ReactJs/. my-app/     # read the stack's README first
cd my-app
docker compose up --build
```

The copy includes `README.md`, `.env.example` and `.dockerignore`: make sure it does not
replace files you want to keep.

## Conventions

- `compose.yml` is for development, `compose.prod.yml` for production.
- Services are named by role; no `container_name`.
- Development has throwaway defaults. Production refuses to start without its secrets.
- Built images are multi-stage, pinned to a version, run as a non-root user and have a health
  check. Dependencies are installed from the lockfile before the source is copied.
- In production only the entry point is published, on `127.0.0.1`. Databases and Redis publish
  nothing.
- Production application containers drop all capabilities and use a read-only filesystem; logs
  are rotated.
- These are single-host setups. Backups, monitoring and TLS certificates are yours to add.

## Smoke test

Creates a new project with the framework's official generator, copies the template in, builds
both stacks and sends real requests. It needs Docker and Bash on Linux; the container that
sends the requests uses the host network.

```bash
scripts/smoke-test.sh Django
```

Set `KEEP_WORK=1` to keep the generated project. CI runs it for every stack on pull requests,
on `master` and once a week.

## License

[MIT](LICENSE)
