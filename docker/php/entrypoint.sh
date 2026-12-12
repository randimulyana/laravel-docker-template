#!/usr/bin/env bash
set -eu

APP_DIR=/var/www/html

cd "$APP_DIR" 2>/dev/null || true

# Only root can change ownership. When the container is started directly as
# www-data (e.g. `docker compose exec -u www-data app ...`) skip this step.
if [ "$(id -u)" = "0" ]; then
    for dir in storage bootstrap/cache; do
        if [ -d "$APP_DIR/$dir" ]; then
            chown -R www-data:www-data "$APP_DIR/$dir" 2>/dev/null || true
        fi
    done

    if [ -d /home/www-data/.composer/cache ]; then
        chown -R www-data:www-data /home/www-data/.composer/cache 2>/dev/null || true
    fi
fi

exec "$@"
