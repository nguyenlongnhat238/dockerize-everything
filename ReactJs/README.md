# React (Vite) with Docker

The Vite dev server for development, a static build served by nginx for production.

## Your project needs

- `package.json` and a committed `package-lock.json`
- Vite, with the default `dist/` output

## Use it

Copy this folder's content into your project root. Keep your own `README.md`, and merge
`.env.example` and `.dockerignore` if you already have them.

```bash
docker compose up --build                                   # http://localhost:5173
docker compose -f compose.prod.yml up -d --build --wait     # http://localhost:8080
```

On Linux, if your user ID is not 1000, run `export APP_UID=$(id -u) APP_GID=$(id -g)` first.

## Variables

All are optional. Copy `.env.example` to `.env` to set them.

| Variable | Default | Meaning |
|---|---|---|
| `WEB_PORT` | `5173` dev, `8080` prod | Port on `127.0.0.1` |
| `APP_UID`, `APP_GID` | `1000` | Owner of files written in development |
| `APP_IMAGE` | `react-app:latest` | Production image name |
| `VITE_API_URL` | empty | Public value compiled into the bundle |

## Notes

- Production serves on `127.0.0.1` only. Put a proxy that terminates TLS (and sets HSTS) in front.
- Unknown paths return `index.html`, which is always revalidated. Files under `/assets/` are
  cached for a year. Health check: `/healthz`.
- nginx does not inherit `add_header` into a block that declares its own, so each such
  `location` includes `nginx/security-headers.conf`. Keep that when you add one, and extend the
  Content-Security-Policy there.
- `VITE_*` values are public and fixed at build time. To add one, declare `ARG` and `ENV` in the
  `build` stage and list it under `build.args` in `compose.prod.yml`. Env files are not copied
  into the image.
- `node_modules` lives in the container. After changing dependencies run
  `docker compose up --build --renew-anon-volumes`.
- Rename the project with `name:` at the top of both Compose files.
