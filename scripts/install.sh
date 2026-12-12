#!/usr/bin/env bash
#
# Install this Docker stack into a Laravel project.
#
#   ./scripts/install.sh --new [target]      scaffold a fresh Laravel app
#   ./scripts/install.sh --attach [target]   add Docker to an existing app
#
# [target] defaults to the directory that contains this repository. When given,
# the Docker files are copied there before the stack is started.
#
# Options:
#   --force    overwrite conflicting files in the target directory
#   --help     show this help
#
set -euo pipefail

SOURCE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

TEMPLATE_FILES=(
    .dockerignore
    .editorconfig
    .env.example
    .gitattributes
    .gitignore
    CONTRIBUTING.md
    LICENSE
    Makefile
    README.md
    compose.yaml
    docker
    scripts
)

info() { printf '\033[36m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[33m!!\033[0m %s\n' "$*"; }
die()  { printf '\033[31mERROR:\033[0m %s\n' "$*" >&2; exit 1; }

usage() {
    cat <<'EOF'
Usage:
  ./scripts/install.sh --new    [target]   scaffold a fresh Laravel app
  ./scripts/install.sh --attach [target]   add Docker to an existing app

Options:
  --force    overwrite conflicting files in the target directory
  --help     show this help
EOF
}

MODE=""
TARGET=""
FORCE=false

while [ $# -gt 0 ]; do
    case "$1" in
        --new|--attach) MODE="$1"; shift ;;
        --force)        FORCE=true; shift ;;
        -h|--help)      usage; exit 0 ;;
        -*)             die "unknown option: $1 (use --help)" ;;
        *)              [ -n "$TARGET" ] && die "only one target directory is allowed"
                        TARGET="$1"; shift ;;
    esac
done

[ -n "$MODE" ] || { usage; exit 1; }

command -v docker >/dev/null 2>&1 || die "docker is not installed"
docker compose version >/dev/null 2>&1 || die "docker compose v2 is required"

if [ -z "$TARGET" ]; then
    TARGET="$SOURCE"
fi
mkdir -p "$TARGET"
TARGET="$(cd "$TARGET" && pwd)"

# ---------------------------------------------------------------------------
# .env helpers (portable across GNU/BSD environments)
# ---------------------------------------------------------------------------
env_set() {
    local key="$1" value="$2"
    if grep -qE "^${key}=" .env; then
        awk -v k="$key" -v v="$value" '
            BEGIN { FS = OFS = "=" }
            $1 == k { print k "=" v; next }
            { print }
        ' .env > .env.tmp && mv .env.tmp .env
    else
        printf '%s=%s\n' "$key" "$value" >> .env
    fi
}

env_set_if_missing() {
    local key="$1" value="$2"
    grep -qE "^${key}=" .env || env_set "$key" "$value"
}

# Use an exported environment variable when present (and persist it), otherwise
# keep the existing .env value or fall back to the default.
env_default() {
    local key="$1" provided="$2" fallback="$3"
    if [ -n "$provided" ]; then
        env_set "$key" "$provided"
    else
        env_set_if_missing "$key" "$fallback"
    fi
}

env_value() {
    local key="$1"
    grep -E "^${key}=" .env | head -n1 | cut -d= -f2- | tr -d '"' || true
}

prepare_env() {
    [ -f .env ] || cp .env.example .env

    env_set UID "$(id -u)"
    env_set GID "$(id -g)"

    local project
    project="$(basename "$TARGET" | tr '[:upper:]' '[:lower:]' | tr -cd 'a-z0-9_-')"
    env_set COMPOSE_PROJECT_NAME "${project:-laravel}"
    env_default TZ "${TZ:-}" UTC
    env_default BIND_HOST "${BIND_HOST:-}" 127.0.0.1
    env_default APP_PORT "${APP_PORT:-}" 8080
    env_default MAILPIT_PORT "${MAILPIT_PORT:-}" 8025
    env_default VITE_PORT "${VITE_PORT:-}" 5173
    env_default PHPMYADMIN_PORT "${PHPMYADMIN_PORT:-}" 8082

    env_default PHP_VERSION "${PHP_VERSION:-}" 8.4
    env_default NODE_VERSION "${NODE_VERSION:-}" 22
    env_default MYSQL_VERSION "${MYSQL_VERSION:-}" 8.4
    env_default NGINX_VERSION "${NGINX_VERSION:-}" alpine
    env_default REDIS_VERSION "${REDIS_VERSION:-}" alpine
    env_default MAILPIT_VERSION "${MAILPIT_VERSION:-}" latest
    env_default PHPMYADMIN_VERSION "${PHPMYADMIN_VERSION:-}" latest
    env_default INSTALL_XDEBUG "${INSTALL_XDEBUG:-}" false
    env_default XDEBUG_MODE "${XDEBUG_MODE:-}" off
    env_default XDEBUG_PORT "${XDEBUG_PORT:-}" 9003
}

configure_laravel_env() {
    env_set DB_CONNECTION mysql
    env_set DB_HOST mysql
    env_set DB_PORT 3306
    env_set_if_missing DB_DATABASE laravel
    env_set_if_missing DB_USERNAME laravel
    env_set_if_missing DB_PASSWORD secret
    env_set_if_missing MYSQL_ROOT_PASSWORD root

    env_set REDIS_CLIENT phpredis
    env_set REDIS_HOST redis
    env_set REDIS_PORT 6379

    env_set CACHE_STORE redis
    env_set CACHE_DRIVER redis # Laravel 10 compatibility
    env_set SESSION_DRIVER redis
    env_set QUEUE_CONNECTION redis

    env_set MAIL_MAILER smtp
    env_set MAIL_HOST mailpit
    env_set MAIL_PORT 1025
    env_set_if_missing MAIL_FROM_ADDRESS '"hello@example.com"'

    env_set APP_URL "http://localhost:$(env_value APP_PORT)"
}

# ---------------------------------------------------------------------------
# Copy the template files into the target (no-op when target is the source).
# ---------------------------------------------------------------------------
sync_template() {
    local src name
    for src in "${TEMPLATE_FILES[@]}"; do
        [ -e "$SOURCE/$src" ] || continue
        name="$(basename "$src")"

        if [ "$TARGET/$src" -ef "$SOURCE/$src" ]; then
            continue
        fi

        if [ -e "$TARGET/$src" ] && [ "$FORCE" != true ]; then
            warn "keeping existing $name"
            continue
        fi

        cp -a "$SOURCE/$src" "$TARGET/$src"
        info "copied $src"
    done
}

# ---------------------------------------------------------------------------
# --new: scaffold Laravel into a temp folder, then merge it into the target.
# ---------------------------------------------------------------------------
scaffold_new() {
    if [ -f "$TARGET/artisan" ]; then
        die "a Laravel app already exists in $TARGET; use --attach instead"
    fi

    shopt -s nullglob dotglob
    local allowed=" .git .github "
    local f
    for f in "${TEMPLATE_FILES[@]}"; do
        allowed+=" $(basename "$f") "
    done
    allowed+=" .env .env.example "

    local unexpected=() entry
    for entry in "$TARGET"/*; do
        entry="$(basename "$entry")"
        case "$allowed" in
            *" $entry "*) ;;
            *) unexpected+=("$entry") ;;
        esac
    done
    shopt -u nullglob dotglob

    if [ ${#unexpected[@]} -gt 0 ]; then
        die "target is not empty (found: ${unexpected[*]}). Use --attach for existing projects."
    fi

    # Resolve dependencies with the same PHP version that will run the app,
    # instead of whatever PHP the Composer image happens to ship.
    info "Downloading a fresh Laravel application (PHP $(env_value PHP_VERSION))..."
    docker compose run --rm --no-deps -u www-data app \
        composer create-project laravel/laravel .laravel-tmp --no-interaction --prefer-dist

    info "Merging Laravel files into $TARGET..."
    local laravel_env="$TARGET/.laravel-tmp/.env"
    [ -f "$laravel_env" ] || laravel_env="$TARGET/.laravel-tmp/.env.example"

    # Start from Laravel's .env (it contains the generated APP_KEY), then keep
    # any infrastructure keys from the file this installer created.
    if [ -f "$TARGET/.env" ]; then
        cp "$TARGET/.env" "$TARGET/.env.pre-scaffold"
    fi
    cp "$laravel_env" "$TARGET/.env"

    if [ -f "$TARGET/.env.pre-scaffold" ]; then
        local line key
        while IFS= read -r line || [ -n "$line" ]; do
            case "$line" in
                ''|'#'*) continue ;;
            esac
            key="${line%%=*}"
            grep -qE "^${key}=" "$TARGET/.env" || printf '%s\n' "$line" >> "$TARGET/.env"
        done < "$TARGET/.env.pre-scaffold"
        rm -f "$TARGET/.env.pre-scaffold"
    fi

    shopt -s nullglob dotglob
    for entry in "$TARGET"/.laravel-tmp/*; do
        local name
        name="$(basename "$entry")"
        if [ "$name" = ".env.example" ] || [ "$name" = ".env" ]; then
            continue
        fi
        if [ -e "$TARGET/$name" ] && [ "$FORCE" != true ]; then
            warn "keeping existing $name"
            continue
        fi
        cp -a "$entry" "$TARGET/$name"
    done
    shopt -u nullglob dotglob

    rm -rf "$TARGET/.laravel-tmp"
}

# ---------------------------------------------------------------------------
# --attach: verify an existing app and copy the stack into it.
# ---------------------------------------------------------------------------
attach_existing() {
    [ -f "$TARGET/artisan" ] || die "no Laravel app found in $TARGET (artisan missing). Use --new to scaffold one."

    sync_template
    [ -f "$TARGET/.env" ] || cp "$TARGET/.env.example" "$TARGET/.env"
}

# ---------------------------------------------------------------------------
# Build and boot the stack.
# ---------------------------------------------------------------------------
build_image() {
    info "Building the application image (the first run can take a few minutes)..."
    docker compose build
}

start_stack() {
    info "Starting containers..."
    docker compose up -d

    info "Waiting for the application container..."
    local i
    for i in $(seq 1 60); do
        if docker compose exec -T app php -v >/dev/null 2>&1; then
            break
        fi
        sleep 2
    done
}

install_dependencies() {
    if [ ! -f vendor/autoload.php ]; then
        info "Installing Composer dependencies..."
        docker compose exec -T -u www-data app \
            composer install --no-interaction --prefer-dist
    fi
}

check_platform() {
    [ -f vendor/composer/installed.json ] || return 0

    local output
    if ! output="$(docker compose exec -T app composer check-platform-reqs 2>&1)"; then
        warn "Composer platform requirements are not satisfied by PHP $(env_value PHP_VERSION):"
        printf '%s\n' "$output" | tail -n 15
        die "set a newer PHP_VERSION in .env (for example 8.4) and run the installer again"
    fi
}

finish_setup() {
    if ! grep -qE '^APP_KEY=base64:' .env; then
        info "Generating application key..."
        docker compose exec -T -u www-data app php artisan key:generate --ansi
    fi

    if [ ! -L public/storage ]; then
        info "Linking the public storage directory..."
        docker compose exec -T -u www-data app php artisan storage:link || warn "storage:link skipped"
    fi

    info "Running migrations..."
    docker compose exec -T -u www-data app php artisan migrate --force || warn "migrations failed - check the database logs"

    local port mailpit phpmyadmin
    port="$(env_value APP_PORT)"
    mailpit="$(env_value MAILPIT_PORT)"
    phpmyadmin="$(env_value PHPMYADMIN_PORT)"

    printf '\n\033[32mDone.\033[0m\n'
    printf '  App:        http://localhost:%s\n' "$port"
    printf '  Mailpit:    http://localhost:%s\n' "$mailpit"
    printf '  phpMyAdmin: http://localhost:%s\n' "$phpmyadmin"
    printf '  Vite:       make vite\n\n'
}

cd "$TARGET"

case "$MODE" in
    --new)
        sync_template
        prepare_env
        build_image
        scaffold_new
        prepare_env
        configure_laravel_env
        start_stack
        install_dependencies
        check_platform
        finish_setup
        ;;
    --attach)
        attach_existing
        prepare_env
        configure_laravel_env
        build_image
        start_stack
        install_dependencies
        check_platform
        finish_setup
        ;;
esac
