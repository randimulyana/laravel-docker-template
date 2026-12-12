# Contributing

Thanks for considering a contribution.

## Development setup

1. Clone or copy the template into a temporary directory so the repository
   itself stays clean.
2. Copy `.env.example` to `.env` and run `./scripts/install.sh --new` to
   scaffold a throwaway Laravel app.
3. Validate your changes:

   ```bash
   docker compose config
   shellcheck scripts/install.sh docker/php/entrypoint.sh
   hadolint docker/php/Dockerfile
   make build && make up
   curl -fsS http://localhost:8080/healthz
   ```

## Guidelines

- Keep the stack **development-oriented**. Production hardening belongs in a
  separate override file, not in the base compose file.
- Prefer environment variables with safe defaults over hardcoded values.
- Keep the base image versions configurable through `.env`.
- Update `README.md` whenever a new service, variable or command is added.
- Test both `--new` and `--attach` modes before opening a pull request.

## Commit messages

Use short, imperative messages, for example:

```
compose: add healthcheck for the queue worker
php: install the redis extension via pecl
```

## License

By contributing you agree that your changes are released under the MIT
license.
