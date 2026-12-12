SHELL := /bin/bash

DC := docker compose
EXEC := $(DC) exec -T -u www-data app

.DEFAULT_GOAL := help

help: ## Show available commands
	@grep -hE '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-14s\033[0m %s\n", $$1, $$2}'

up: ## Start all containers
	$(DC) up -d

down: ## Stop containers
	$(DC) down

destroy: ## Stop containers and delete volumes (database is lost!)
	$(DC) down -v

build: ## Rebuild the app image
	$(DC) build --pull

restart: ## Restart all containers
	$(DC) restart

ps: ## Show container status
	$(DC) ps

logs: ## Follow container logs
	$(DC) logs -f --tail=100

shell: ## Open a root shell in the app container
	$(DC) exec app bash

artisan: ## Run artisan, e.g. make artisan CMD="about"
	$(EXEC) php artisan $(CMD)

composer: ## Run composer, e.g. make composer CMD="require laravel/sanctum"
	$(EXEC) composer $(CMD)

test: ## Run the test suite
	$(EXEC) php artisan test

migrate: ## Run database migrations
	$(EXEC) php artisan migrate

fresh: ## Rebuild the database with seed data
	$(EXEC) php artisan migrate:fresh --seed

npm: ## Run npm in the node container, e.g. make npm CMD="install"
	$(DC) --profile vite run --rm node npm $(CMD)

assets: ## Build frontend assets inside the container
	$(DC) --profile vite run --rm node sh -lc 'npm install && npm run build'

vite: ## Start the Vite dev server (VITE_PORT)
	$(DC) --profile vite up -d node

vite-down: ## Stop the Vite dev server
	$(DC) --profile vite stop node

mail: ## Show the Mailpit URL
	@port=$$(awk -F= '/^MAILPIT_PORT=/{print $$2}' .env 2>/dev/null); echo "Mailpit: http://localhost:$${port:-8025}"

db: ## Show the phpMyAdmin URL
	@port=$$(awk -F= '/^PHPMYADMIN_PORT=/{print $$2}' .env 2>/dev/null); echo "phpMyAdmin: http://localhost:$${port:-8082}"

install: ## Scaffold a new Laravel app into this directory
	./scripts/install.sh --new

attach: ## Add this Docker setup to an existing Laravel app
	./scripts/install.sh --attach

.PHONY: help up down destroy build restart ps logs shell artisan composer test migrate fresh npm assets vite vite-down mail db install attach
