# Next.js with Docker

`next dev` for development, the standalone server for production.

## Your project needs

- `package.json` and a committed `package-lock.json`
- `output: "standalone"` in `next.config`:

```ts
const nextConfig: NextConfig = {
  output: "standalone",
};
```

## Use it

Copy this folder's content into your project root. Keep your own `README.md`, and merge
`.env.example` and `.dockerignore` if you already have them.

```bash
docker compose up --build                                   # http://localhost:3000
docker compose -f compose.prod.yml up -d --build --wait     # http://localhost:3000
```

On Linux, if your user ID is not 1000, run `export APP_UID=$(id -u) APP_GID=$(id -g)` first.

## Variables

All are optional. Copy `.env.example` to `.env` to set them.

| Variable | Default | Meaning |
|---|---|---|
| `WEB_PORT` | `3000` | Port on `127.0.0.1` |
| `APP_UID`, `APP_GID` | `1000` | Owner of files written in development |
| `APP_IMAGE` | `next-app:latest` | Production image name |
| `HEALTHCHECK_PATH` | `/` | Path requested by the health check; a small route handler is cheaper |
| `NEXT_PUBLIC_API_URL` | empty | Public value compiled into the bundle |

## Notes

- Only `.next/cache` and `/tmp` are writable in production, and both are lost on restart.
- Server-only settings belong under `environment:` of `web` in `compose.prod.yml`.
- `NEXT_PUBLIC_*` values are public and fixed at build time. To add one, declare `ARG` and `ENV`
  in the `build` stage and list it under `build.args`.
- `node_modules` lives in the container. After changing dependencies run
  `docker compose up --build --renew-anon-volumes`.
