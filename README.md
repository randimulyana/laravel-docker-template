# Laravel Docker Template

A batteries-included Docker development environment for Laravel: PHP-FPM, Nginx,
MySQL, Redis, Mailpit, phpMyAdmin, a queue worker, a scheduler, and an on-demand
Vite container — all wired together with healthchecks, configurable versions and
host-user mapping so you never fight file permissions again.

> **Development only.** This stack is tuned for local development. It exposes
> default passwords and disables some durability/security features for speed.
> Do not deploy it as-is to production.

---

## Features

- **Configurable everything** — PHP, Node, MySQL, Nginx, Redis versions and all
  ports live in `.env`.
- **No permission pain** — the container `www-data` user is built with your host
  `UID`/`GID`, so bind-mounted files just work.
- **Real readiness checks** — MySQL, Redis, PHP-FPM and Nginx have healthchecks,
  and services start in the right order (`depends_on: condition: service_healthy`).
- **Background workers included** — `queue:work` and `schedule:work` run as
  dedicated services and wait until Laravel exists.
- **Email testing** — Mailpit catches everything on `http://localhost:8025`.
- **Database UI** — phpMyAdmin is available on `http://localhost:8082` and talks
  to MySQL over the internal Docker network.
- **Xdebug on demand** — opt in with one build arg, no image bloat by default.
- **Two install modes** — scaffold a brand-new Laravel app or attach the stack to
  an existing one.

---

## Requirements

- Docker Engine 24+ with Compose v2 (`docker compose`)
- On Linux: nothing else — PHP, Composer and Node run inside containers
- macOS/Windows: Docker Desktop

---

## Quick start

### Option A — New project (use this template)

```bash
git clone https://github.com/YOUR_USER/YOUR_REPO.git my-app
cd my-app
./scripts/install.sh --new
```

Replace `YOUR_USER/YOUR_REPO` with the GitHub repository that hosts this
template. That downloads the latest Laravel release, generates the app key,
links storage, runs migrations and starts the stack.

`--new` refuses to run when `artisan` already exists; use `--attach` for an
existing application.

You can override any setting for a single run, for example:

```bash
APP_PORT=9080 MAILPIT_PORT=9025 ./scripts/install.sh --new
```

### Option B — Existing Laravel project

```bash
git clone https://github.com/YOUR_USER/YOUR_REPO.git docker-template
./docker-template/scripts/install.sh --attach /path/to/your-app
```

Or copy `compose.yaml`, `docker/`, `Makefile`, `.env.example` and `scripts/` into
your project, then run:

```bash
./scripts/install.sh --attach
```

The script only fills in the Docker-related keys (`DB_HOST`, `REDIS_HOST`,
`MAIL_HOST`, ...) and never overwrites existing credentials.

> **Heads up:** `--attach` forces the stack drivers to MySQL and Redis
> (`DB_CONNECTION`, `CACHE_STORE`, `SESSION_DRIVER`, `QUEUE_CONNECTION`). Back
> up an existing `.env` first if the project uses SQLite, PostgreSQL or the
> `database` queue driver. It also requires `artisan`; point it at a real
> Laravel application.

Add `--force` to overwrite template files (`compose.yaml`, `Makefile`, `README.md`,
...) that already exist in the target directory. Without it they are kept.

### Access

| Service    | URL                    |
| ---------- | ---------------------- |
| Laravel    | http://localhost:8080  |
| Mailpit    | http://localhost:8025  |
| phpMyAdmin | http://localhost:8082  |
| Vite       | http://localhost:5173  |
| MySQL      | internal only (`mysql:3306`) |
| Redis      | internal only (`redis:6379`) |

Sign in to phpMyAdmin with the `DB_USERNAME` / `DB_PASSWORD` values from `.env`
(`laravel` / `secret` by default). The MySQL root account uses `root` /
`MYSQL_ROOT_PASSWORD` (`root` by default).

---

## Services

| Service      | Image                    | Purpose                                         |
| ------------ | ------------------------ | ----------------------------------------------- |
| `app`        | `docker/php/Dockerfile`  | PHP-FPM 8.4 + extensions + Composer             |
| `nginx`      | `nginx:alpine`           | Web server, serves `/public`                    |
| `mysql`      | `mysql:8.4`              | Database (persistent named volume)              |
| `redis`      | `redis:alpine`           | Cache, sessions and queues                      |
| `mailpit`    | `axllent/mailpit`        | SMTP sink + web UI                              |
| `phpmyadmin` | `phpmyadmin`             | Database UI for the MySQL service               |
| `queue`      | same as `app`            | `php artisan queue:work`                        |
| `scheduler`  | same as `app`            | `php artisan schedule:work`                     |
| `node`       | `node:22-alpine`         | Vite dev server / asset builds (profile `vite`) |

```mermaid
flowchart LR
  browser([Browser]) -->|:8080| nginx
  nginx -->|FastCGI :9000| app
  queue --> mysql
  scheduler --> mysql
  app --> mysql[(MySQL)]
  app --> redis[(Redis)]
  queue --> redis
  app -->|SMTP :1025| mailpit
  browser -->|:8025| mailpit
  browser -->|:8082| phpmyadmin
  phpmyadmin --> mysql
  browser -->|:5173| node
  node -.->|assets| app
```

---

## Configuration

All settings live in `.env`. Docker Compose reads the same file Laravel uses, so
credentials stay in sync automatically.

### Infrastructure

| Variable               | Default     | Description                                               |
| ---------------------- | ----------- | --------------------------------------------------------- |
| `COMPOSE_PROJECT_NAME` | folder name | Prefix for containers and volumes (set by the installer)  |
| `TZ`                   | `UTC`       | Container timezone (MySQL, PHP)                           |
| `BIND_HOST`            | `127.0.0.1` | Host interface for published ports (`0.0.0.0` = LAN)     |
| `PHP_VERSION`          | `8.4`       | `php:<version>-fpm` base image                            |
| `NODE_VERSION`         | `22`        | Node image used for Vite                                  |
| `MYSQL_VERSION`        | `8.4`       | MySQL image tag                                           |
| `NGINX_VERSION`        | `alpine`    | Nginx image tag                                           |
| `REDIS_VERSION`        | `alpine`    | Redis image tag                                           |
| `MAILPIT_VERSION`      | `latest`    | Mailpit image tag                                         |
| `PHPMYADMIN_VERSION`   | `latest`    | phpMyAdmin image tag                                      |
| `APP_PORT`             | `8080`      | Host port for the web server                              |
| `VITE_PORT`            | `5173`      | Host port for the Vite dev server                         |
| `MAILPIT_PORT`         | `8025`      | Host port for the Mailpit UI                              |
| `PHPMYADMIN_PORT`      | `8082`      | Host port for the phpMyAdmin UI                           |
| `UID` / `GID`          | host user   | Container user mapping                                    |
| `INSTALL_XDEBUG`       | `false`     | Install Xdebug (rebuild required)                         |
| `XDEBUG_MODE`          | `off`       | `off`, `debug`, `develop`, `coverage`                     |
| `XDEBUG_PORT`          | `9003`      | Host port used by Xdebug                                  |

### Laravel

`DB_*`, `REDIS_*`, `MAIL_*`, `CACHE_STORE`, `SESSION_DRIVER` and
`QUEUE_CONNECTION` are preconfigured for the containers. Do not change the
hostnames (`mysql`, `redis`, `mailpit`) unless you rename the services.

### PHP / Laravel compatibility

The default PHP version is a sensible baseline. Change `PHP_VERSION` to target a
different framework release, then rebuild.

| Laravel | Supported PHP | Works with default `PHP_VERSION=8.4` |
| ------- | ------------- | ------------------------------------ |
| 13      | 8.3 – 8.5     | Yes (current 13.x dependencies need ≥ 8.4.1) |
| 12      | 8.2 – 8.5     | Yes                                  |
| 11      | 8.2 – 8.4     | Yes                                  |
| 10      | 8.1 – 8.4     | Yes                                  |
| 9       | 8.0 – 8.2     | Unofficial — set `PHP_VERSION=8.2`   |
| ≤ 8     | 7.3 – 8.1     | No — set `PHP_VERSION` accordingly   |

---

## Common commands

Run `make` to list everything.

| Command                  | Description                                  |
| ------------------------ | -------------------------------------------- |
| `make up` / `make down`  | Start / stop the stack                       |
| `make build`             | Rebuild the app image                        |
| `make logs`              | Follow logs                                  |
| `make shell`             | Root shell inside `app`                      |
| `make artisan CMD="..."` | Run an Artisan command                       |
| `make composer CMD="..."`| Run Composer                                 |
| `make test`              | Run the test suite                           |
| `make migrate`           | Run migrations                               |
| `make fresh`             | Drop everything and re-migrate with seeds    |
| `make npm CMD="..."`     | Run npm inside the node container            |
| `make assets`            | Build frontend assets inside the container   |
| `make vite`              | Start the Vite dev server                    |
| `make mail`              | Print the Mailpit URL                        |
| `make db`                | Print the phpMyAdmin URL                     |
| `make destroy`           | Stop and delete volumes (**data loss**)      |

Raw compose works too:

```bash
docker compose exec -u www-data app php artisan about
docker compose run --rm --profile vite node npm run build
```

---

## Xdebug

1. In `.env`:

   ```env
   INSTALL_XDEBUG=true
   XDEBUG_MODE=debug
   ```

2. Rebuild: `make build && make up`
3. Point your IDE at port `9003`. VS Code `launch.json`:

   ```json
   {
     "name": "Listen for Xdebug",
     "type": "php",
     "request": "launch",
     "port": 9003,
     "pathMappings": {
       "/var/www/html": "${workspaceFolder}"
     }
   }
   ```

Set `XDEBUG_MODE=off` (and run `make restart`) to disable debugging without a
rebuild.

---

## Queue and scheduler

Both run automatically and wait for the `artisan` file to appear, so a fresh
checkout does not crash-loop. Logs:

```bash
docker compose logs -f queue scheduler
```

If you use the `database` queue driver, run `make migrate` first. With the
default `redis` driver no extra table is needed.

---

## Vite

The `node` service is opt-in via a Compose profile:

```bash
make vite      # dev server on VITE_PORT (default 5173)
make assets    # production build into public/build
```

The container listens on the `VITE_PORT` host port, so the browser can reach
HMR on `http://localhost:<VITE_PORT>`. When you change `VITE_PORT`, update
`VITE_DEV_SERVER_URL` in `.env` too.

If you expose the stack on your LAN (`BIND_HOST=0.0.0.0`) and open the app from
another device, set `server.hmr.host` in `vite.config.js` to the host machine's
IP so the HMR websocket does not point at `localhost`.

---

## Project structure

```
.
├── .dockerignore
├── .editorconfig
├── .env.example              # all configurable variables
├── .gitattributes
├── .gitignore
├── .github/workflows/ci.yml  # compose validation + shell syntax checks
├── CONTRIBUTING.md
├── LICENSE
├── Makefile                  # daily shortcuts
├── README.md
├── compose.yaml              # services, healthchecks, networks, volumes
├── scripts/install.sh        # --new / --attach installer
└── docker/
    ├── php/
    │   ├── Dockerfile        # multi-stage, Xdebug toggle, redis ext
    │   ├── entrypoint.sh     # permission fixes, then exec
    │   └── conf.d/           # php.ini, xdebug.ini
    ├── nginx/default.conf    # Laravel-friendly server block
    └── mysql/my.cnf          # utf8mb4 + dev tuning
```

---

## Troubleshooting

**Permission denied in `storage/` or `bootstrap/cache`**
Your `UID`/`GID` in `.env` probably do not match the host user. Run
`id -u` / `id -g`, update `.env`, then `make build`.

**`Port is already allocated`**
Change `APP_PORT`, `MAILPIT_PORT`, `PHPMYADMIN_PORT` or `VITE_PORT` in `.env` and
`make up`.

**MySQL keeps restarting**
Check `docker compose logs mysql`. A corrupt volume can be reset with
`make destroy` (this deletes the database).

**Nginx returns 404 for every route**
Laravel is not installed yet, or `public/index.php` is missing. Run
`./scripts/install.sh --new` or `--attach`.

**MySQL 8.4 authentication errors from an old client**
MySQL 8.4 removed `mysql_native_password`. PHP 8.1+ is unaffected. Upgrade old
CLI tools or set `MYSQL_VERSION=8.0`.

**Slow file access on macOS/Windows**
Use named volumes for `vendor`/`node_modules` or enable VirtioFS. The Compose
file already isolates `node_modules` in a volume.

**`make artisan` fails with a database error**
The database may still be initializing. Wait for `docker compose ps` to show
`healthy`, then retry.

---

## Security notes

- Default credentials (`laravel` / `secret`, root password `root`) are for local
  use only.
- `.env` is git-ignored. Never commit real secrets.
- Published ports bind to `127.0.0.1` by default. Set `BIND_HOST=0.0.0.0` only
  when you intentionally need LAN access.
- MySQL and Redis are not published to the host; phpMyAdmin is the only host
  entry point to the database and is meant for local development only.
- Image tags default to floating (`latest`, `alpine`). Pin `*_VERSION` values in
  `.env` if you need reproducible builds.
- For production, add an override that pins image digests, disables Xdebug,
  enables `opcache.validate_timestamps=0`, and uses real secrets.

---

## License

[MIT](LICENSE)
