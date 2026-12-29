# syntax=docker/dockerfile:1
# Entry points: src/server.js (HTTP API) and src/worker.js (queue consumer).
ARG NODE_VERSION=24

# ---- production dependencies (cached until the lockfile changes) ----
FROM node:${NODE_VERSION}-alpine AS prod-deps
WORKDIR /app
COPY package.json package-lock.json ./
RUN --mount=type=cache,target=/root/.npm npm ci --omit=dev

# ---- all dependencies ----
FROM node:${NODE_VERSION}-alpine AS deps
WORKDIR /app
COPY package.json package-lock.json ./
RUN --mount=type=cache,target=/root/.npm npm ci

# ---- development: `docker compose up` ----
FROM node:${NODE_VERSION}-alpine AS dev
# Match the host user so files written to the mounted source stay yours.
ARG APP_UID=1000
ARG APP_GID=1000
ENV NODE_ENV=development HOME=/tmp PORT=3000 HEALTHCHECK_PATH=/healthz
# Some tools look the current user up, so the host UID needs an entry.
RUN getent passwd "${APP_UID}" >/dev/null \
    || echo "app:x:${APP_UID}:${APP_GID}::/tmp:/sbin/nologin" >> /etc/passwd
WORKDIR /app
COPY --from=deps --chown=${APP_UID}:${APP_GID} /app/node_modules ./node_modules
COPY --chown=${APP_UID}:${APP_GID} . .
USER ${APP_UID}:${APP_GID}
EXPOSE 3000
HEALTHCHECK --interval=10s --timeout=5s --start-period=20s --retries=6 \
    CMD ["sh", "-c", "wget -q -O /dev/null \"http://127.0.0.1:${PORT}${HEALTHCHECK_PATH}\""]
CMD ["node", "--watch", "src/server.js"]

# ---- production (default target) ----
# A project that compiles (TypeScript) adds a build stage from `deps` and copies its output.
FROM node:${NODE_VERSION}-alpine AS production
ENV NODE_ENV=production PORT=3000 HEALTHCHECK_PATH=/healthz
WORKDIR /app
COPY --from=prod-deps /app/node_modules ./node_modules
COPY . .
# The "node" user of the base image.
USER 1000
EXPOSE 3000
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD ["sh", "-c", "wget -q -O /dev/null \"http://127.0.0.1:${PORT}${HEALTHCHECK_PATH}\""]
CMD ["node", "src/server.js"]
