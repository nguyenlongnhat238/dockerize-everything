# Angular with Docker

The Angular CLI dev server for development, a static build served by nginx for production.

## Your project needs

- `package.json` and a committed `package-lock.json`
- a single project whose `ng build` writes `dist/<name>/browser/index.html` (the `application`
  builder, without server-side rendering)

## Use it

Copy this folder's content into your project root. Keep your own `README.md`, and merge
`.env.example` and `.dockerignore` if you already have them.

```bash
docker compose up --build                                   # http://localhost:4200
docker compose -f compose.prod.yml up -d --build --wait     # http://localhost:8080
```

On Linux, if your user ID is not 1000, run `export APP_UID=$(id -u) APP_GID=$(id -g)` first.

## Variables

All are optional. Copy `.env.example` to `.env` to set them.

| Variable | Default | Meaning |
|---|---|---|
| `WEB_PORT` | `4200` dev, `8080` prod | Port on `127.0.0.1` |
| `APP_UID`, `APP_GID` | `1000` | Owner of files written in development |
| `APP_IMAGE` | `angular-app:latest` | Production image name |

## Notes

- Production serves on `127.0.0.1` only. Put a proxy that terminates TLS (and sets HSTS) in front.
- Unknown paths return `index.html`, which is always revalidated. Files with a content hash are
  cached for a year. Health check: `/healthz`.
- nginx does not inherit `add_header` into a block that declares its own, so each such
  `location` includes `nginx/security-headers.conf`. Keep that when you add one, and extend the
  Content-Security-Policy there.
- `node_modules` lives in the container. After changing dependencies run
  `docker compose up --build --renew-anon-volumes`.
- Rename the project with `name:` at the top of both Compose files.
