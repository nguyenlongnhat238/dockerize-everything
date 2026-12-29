# syntax=docker/dockerfile:1
ARG NODE_VERSION=24
ARG NGINX_VERSION=1.30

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
ENV HOME=/tmp NG_CLI_ANALYTICS=false
# Some tools look the current user up, so the host UID needs an entry.
RUN getent passwd "${APP_UID}" >/dev/null \
    || echo "app:x:${APP_UID}:${APP_GID}::/tmp:/sbin/nologin" >> /etc/passwd
WORKDIR /app
COPY --from=deps --chown=${APP_UID}:${APP_GID} /app/node_modules ./node_modules
COPY --chown=${APP_UID}:${APP_GID} . .
USER ${APP_UID}:${APP_GID}
EXPOSE 5173
HEALTHCHECK --interval=10s --timeout=5s --start-period=60s --retries=6 \
    CMD ["wget", "-q", "-O", "/dev/null", "http://127.0.0.1:5173/"]
CMD ["node_modules/.bin/vite", "--host", "0.0.0.0", "--port", "5173", "--strictPort"]

# ---- static build ----
FROM deps AS build
# VITE_* values are compiled into the bundle and are public. Declare each one here
# and under `build.args` in compose.prod.yml.
ARG VITE_API_URL=""
ENV VITE_API_URL=$VITE_API_URL
COPY . .
RUN npm run build

# ---- production (default target) ----
FROM nginxinc/nginx-unprivileged:${NGINX_VERSION}-alpine AS production
COPY nginx/default.conf /etc/nginx/conf.d/default.conf
COPY nginx/security-headers.conf /etc/nginx/snippets/security-headers.conf
COPY --from=build /app/dist /usr/share/nginx/html
# The unprivileged "nginx" user of the base image.
USER 101
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
    CMD ["wget", "-q", "-O", "/dev/null", "http://127.0.0.1:8080/healthz"]
