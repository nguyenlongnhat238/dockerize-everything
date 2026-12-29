# syntax=docker/dockerfile:1
# Requires `output: "standalone"` in next.config.
ARG NODE_VERSION=24

# ---- dependencies (cached until the lockfile changes) ----
FROM node:${NODE_VERSION}-alpine AS deps
WORKDIR /app
COPY package.json package-lock.json ./
RUN --mount=type=cache,target=/root/.npm npm ci

# ---- development: `docker compose up` ----
FROM node:${NODE_VERSION}-alpine AS dev
# Match the host user so files written to the mounted source stay yours.
ARG APP_UID=1000
ARG APP_GID=1000
ENV HOME=/tmp NEXT_TELEMETRY_DISABLED=1
# Some tools look the current user up, so the host UID needs an entry.
RUN getent passwd "${APP_UID}" >/dev/null \
    || echo "app:x:${APP_UID}:${APP_GID}::/tmp:/sbin/nologin" >> /etc/passwd
WORKDIR /app
COPY --from=deps --chown=${APP_UID}:${APP_GID} /app/node_modules ./node_modules
COPY --chown=${APP_UID}:${APP_GID} . .
USER ${APP_UID}:${APP_GID}
EXPOSE 3000
HEALTHCHECK --interval=10s --timeout=10s --start-period=60s --retries=6 \
    CMD ["wget", "-q", "-O", "/dev/null", "http://127.0.0.1:3000/"]
CMD ["node_modules/.bin/next", "dev", "--hostname", "0.0.0.0", "--port", "3000"]

# ---- build ----
FROM deps AS build
ENV NEXT_TELEMETRY_DISABLED=1
# NEXT_PUBLIC_* values are compiled into the bundle and are public. Declare each
# one here and under `build.args` in compose.prod.yml.
ARG NEXT_PUBLIC_API_URL=""
ENV NEXT_PUBLIC_API_URL=$NEXT_PUBLIC_API_URL
COPY . .
RUN mkdir -p public && npm run build
RUN if [ ! -f .next/standalone/server.js ]; then \
      echo 'Set output: "standalone" in next.config' >&2; exit 1; \
    fi

# ---- production (default target) ----
FROM node:${NODE_VERSION}-alpine AS production
ENV NODE_ENV=production NEXT_TELEMETRY_DISABLED=1 HOSTNAME=0.0.0.0 PORT=3000 HEALTHCHECK_PATH=/
WORKDIR /app
COPY --from=build /app/public ./public
COPY --from=build /app/.next/standalone ./
COPY --from=build /app/.next/static ./.next/static
# Only the cache has to be writable.
RUN mkdir -p .next/cache && chown node:node .next/cache
# The "node" user of the base image.
USER 1000
EXPOSE 3000
HEALTHCHECK --interval=30s --timeout=5s --start-period=15s --retries=3 \
    CMD ["sh", "-c", "wget -q -O /dev/null \"http://127.0.0.1:3000${HEALTHCHECK_PATH}\""]
CMD ["node", "server.js"]
