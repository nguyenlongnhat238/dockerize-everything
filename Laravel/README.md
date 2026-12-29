# Laravel with Docker

PHP-FPM, nginx, MySQL, Redis, a queue worker and the scheduler. Vite and phpMyAdmin in
development.

## Your project needs

- `composer.json` and `composer.lock`
- `package.json` and a committed `package-lock.json` (a new project has none:
  `npm install --package-lock-only`)
- `npm run build` writing to `public/build` (the default)

## Use it

Copy this folder's content into your project root. **Do not overwrite** your `README.md` or
`.env.example`: append the variables of this `.env.example` to yours.

```bash
docker compose up --build      # http://localhost:8000, phpMyAdmin on http://localhost:8081
docker compose exec web php artisan tinker
```

Development uses the `APP_KEY` of your `.env`. The `migrate` service runs `composer install`
and the migrations on each start. On Linux, if your user ID is not 1000, run
`export APP_UID=$(id -u) APP_GID=$(id -g)` first.

Production:

```bash
# set the required variables in .env, then
docker compose -f compose.prod.yml up -d --build --wait
```

## Variables

| Variable | Default | Meaning |
|---|---|---|
| `APP_KEY` | required | `php artisan key:generate --show` |
| `APP_URL` | required in production | Public address |
| `DB_DATABASE`, `DB_USERNAME`, `DB_PASSWORD` | `laravel`, `laravel`, `dev`; required in production | The user must not be `root` |
| `MYSQL_ROOT_PASSWORD` | `dev`, required in production | MySQL administrator |
| `REDIS_PASSWORD` | none in development, required in production | Replace the `null` of a new project |
| `WEB_PORT`, `VITE_PORT`, `PMA_PORT` | `8000`, `5173`, `8081` | Ports on `127.0.0.1` |
| `APP_UID`, `APP_GID` | `1000` | Development only |
| `APP_IMAGE`, `WEB_IMAGE` | `laravel-app:latest`, `laravel-app-proxy:latest` | Production image names |

## Notes

- `docker/entrypoint.sh` caches configuration, routes, views and events when a container
  starts, so a changed variable needs a restart. `env()` only works inside `config/`.
- The code in the image is immutable and opcache does not check for changes.
- Only the `migrate` service applies migrations. Run one `scheduler` only.
- `storage/` is a named volume in production; files under `storage/app/public` are served at
  `/storage/`. Back it up together with `db_data`.
- nginx tells PHP about HTTPS from `X-Forwarded-Proto`. To also get the real client address,
  configure trusted proxies in `bootstrap/app.php`.
- `worker` and `scheduler` have no health check: the restart policy covers a crash.
- The extensions are `bcmath`, `intl`, `opcache`, `pcntl`, `pdo_mysql`, `redis` and `zip`;
  add others in the `base` stage of the `Dockerfile`.
- In development the worker reloads with `docker compose restart worker`. After changing
  `package.json` run `docker compose up --build --renew-anon-volumes`.
