#!/bin/sh
# Cache the configuration at start, when the environment variables are known.
set -e

php artisan config:cache
php artisan route:cache
php artisan view:cache
php artisan event:cache

exec docker-php-entrypoint "$@"
