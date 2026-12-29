# syntax=docker/dockerfile:1
# Targets: `production` (PHP-FPM) and `proxy` (nginx with public/), `dev` and `node-dev`.
ARG PHP_VERSION=8.5
ARG NODE_VERSION=24
ARG NGINX_VERSION=1.30
ARG PHPREDIS_VERSION=6.4.0

FROM composer:2 AS composer-bin

# ---- PHP with the extensions ----
FROM php:${PHP_VERSION}-fpm-alpine AS base
ARG PHPREDIS_VERSION
# The build packages are a list that must be split.
# hadolint ignore=DL3018,SC2086
RUN apk add --no-cache fcgi icu-libs libzip \
    && apk add --no-cache --virtual .build-deps $PHPIZE_DEPS icu-dev libzip-dev \
    && docker-php-ext-install -j2 bcmath intl pcntl pdo_mysql zip \
    && pecl install "redis-${PHPREDIS_VERSION}" \
    && docker-php-ext-enable redis \
    && apk del .build-deps \
    && rm -rf /tmp/pear
COPY docker/php-fpm.conf /usr/local/etc/php-fpm.d/zz-app.conf
COPY docker/php.ini /usr/local/etc/php/conf.d/app.ini
WORKDIR /var/www/html
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD ["sh", "-c", "SCRIPT_NAME=/fpm-ping SCRIPT_FILENAME=/fpm-ping REQUEST_METHOD=GET cgi-fcgi -bind -connect 127.0.0.1:9000 | grep -q pong"]

# ---- PHP dependencies (cached until composer.lock changes) ----
FROM base AS vendor
COPY --from=composer-bin /usr/bin/composer /usr/local/bin/composer
COPY composer.json composer.lock ./
RUN --mount=type=cache,target=/tmp/composer-cache \
    COMPOSER_CACHE_DIR=/tmp/composer-cache \
    composer install --no-dev --no-scripts --no-autoloader --prefer-dist --no-interaction

# ---- JavaScript dependencies ----
FROM node:${NODE_VERSION}-alpine AS node-deps
WORKDIR /app
COPY package.json package-lock.json ./
RUN --mount=type=cache,target=/root/.npm npm ci

# ---- Vite dev server ----
FROM node:${NODE_VERSION}-alpine AS node-dev
ARG APP_UID=1000
ARG APP_GID=1000
ENV HOME=/tmp
WORKDIR /app
COPY --from=node-deps --chown=${APP_UID}:${APP_GID} /app/node_modules ./node_modules
USER ${APP_UID}:${APP_GID}

# ---- built assets ----
FROM node-deps AS assets
COPY . .
# Some stylesheets and plugins read files from vendor/.
COPY --from=vendor /var/www/html/vendor ./vendor
RUN npm run build

# ---- development: `docker compose up` ----
FROM base AS dev
ARG APP_UID=1000
ARG APP_GID=1000
ENV HOME=/tmp COMPOSER_HOME=/tmp/composer
RUN cp "$PHP_INI_DIR/php.ini-development" "$PHP_INI_DIR/php.ini" \
    && echo 'opcache.validate_timestamps=1' > /usr/local/etc/php/conf.d/dev.ini \
    && echo 'opcache.revalidate_freq=0' >> /usr/local/etc/php/conf.d/dev.ini
COPY --from=composer-bin /usr/bin/composer /usr/local/bin/composer
COPY composer.json composer.lock ./
RUN composer install --no-scripts --no-autoloader --prefer-dist --no-interaction \
    && chown -R "${APP_UID}:${APP_GID}" vendor
USER ${APP_UID}:${APP_GID}

# ---- application code ----
FROM base AS app
COPY --from=composer-bin /usr/bin/composer /usr/local/bin/composer
COPY . .
COPY --from=vendor /var/www/html/vendor ./vendor
COPY --from=assets /app/public/build ./public/build
RUN rm -f public/hot bootstrap/cache/*.php \
    && mkdir -p storage/app/public storage/app/private storage/framework/cache/data \
        storage/framework/sessions storage/framework/views storage/logs bootstrap/cache \
    && composer dump-autoload --no-dev --optimize --no-interaction \
    && rm /usr/local/bin/composer \
    && chown -R www-data:www-data storage bootstrap/cache

# ---- nginx ----
FROM nginxinc/nginx-unprivileged:${NGINX_VERSION}-alpine AS proxy
COPY docker/nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=app /var/www/html/public /var/www/html/public
# The unprivileged "nginx" user of the base image.
USER 101
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD ["wget", "-q", "-O", "/dev/null", "http://127.0.0.1:8080/up"]

# ---- production (default target) ----
FROM app AS production
ENV APP_ENV=production
RUN cp "$PHP_INI_DIR/php.ini-production" "$PHP_INI_DIR/php.ini"
COPY --chmod=755 docker/entrypoint.sh /usr/local/bin/app-entrypoint
# www-data
USER 82
ENTRYPOINT ["app-entrypoint"]
CMD ["php-fpm"]
