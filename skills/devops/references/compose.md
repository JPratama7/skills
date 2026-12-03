# Compose for local dev

`compose.yml` runs the app plus its dependencies locally. It is not the
production deploy mechanism on managed platforms — but see `vps.md` for its
second, optional role on a plain VPS.

### When to write one

- The app needs a database, cache, queue, or other sibling service to run.
- The user asks for `docker compose up` to work.
- The deploy target is a plain VPS — a minimal prod compose file is a
  legitimate convenience even for one service (see `vps.md`), provided the
  plain `docker run` equivalent always works too.
- The repo already has one — extend it.

Skip it when the service is standalone and the target is a managed platform,
or when dependencies are managed externally (hosted Postgres, etc.) — a
compose file that only wraps `docker run` adds indirection without value.

### Shape

```yaml
services:
  app:
    build: .
    ports:
      - "3000:3000"
    env_file: .env          # local only; never commit real values
    depends_on:
      db:
        condition: service_healthy
    volumes:
      - .:/app              # optional: live-reload dev mount
      - /app/node_modules   # keep container's node_modules, don't overwrite
    command: npm run dev    # override the production CMD for dev

  db:
    image: postgres:16-alpine
    environment:
      POSTGRES_USER: app
      POSTGRES_PASSWORD: localdev
      POSTGRES_DB: app
    volumes:
      - db-data:/var/lib/postgresql/data
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U app"]
      interval: 5s
      timeout: 3s
      retries: 10

volumes:
  db-data:
```

### Conventions

- **Health-gate dependencies.** `depends_on` alone only waits for container
  start, not readiness. Pair it with a `healthcheck` + `service_healthy` so the
  app doesn't crash-loop waiting for Postgres to accept connections.
- **Use `env_file: .env` for dev secrets**, and ship `.env.example` with
  placeholders. The app reads the same var names locally and in production.
- **Bind-mount source for dev, not prod.** The `volumes` mount makes code
  changes visible without rebuilds. If the production image bakes the source,
  keep a separate `compose.yml` (dev) vs. relying on the Dockerfile (prod), or
  use a `command` override + mount as above.
- **Name services by role** (`db`, `cache`, `app`), not by image
  (`postgres`, `redis`). Compose DNS resolves service names — the app's
  `DATABASE_URL` becomes `postgres://app:localdev@db:5432/app`.
- **Pin dependency images** (`postgres:16-alpine`, not `postgres:latest`).
- **Named volumes for stateful data.** Bind-mounting a host dir into Postgres
  causes permission problems on Linux; named volumes just work.
- **Ports**: publish only what a developer needs (`"3000:3000"`). Internal
  services don't need host ports — the compose network handles it.

### Verify

```bash
docker compose up --build
# in another shell:
docker compose ps        # all services healthy/running
curl localhost:3000/health
docker compose down -v   # clean teardown check
```

`down -v` deletes the named volume — warn the user before suggesting it if the
dev database has data worth keeping.
