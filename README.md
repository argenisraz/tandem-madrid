# Tandem Madrid

Language-exchange board for international postgraduate students in Madrid: you say which language you can
teach and which one you want to practise, and the app shows who matches you.

Assignment for the *Cloud Deployments* seminar (UPM). The focus is how it is deployed, not the app code.

```
web/   static HTML + JS   → Azure Blob Storage static website
api/   Python (FastAPI)   → container → Azure Container Apps
db     PostgreSQL         → Azure Database for PostgreSQL (managed)
```

## Run it locally

```bash
docker compose up --build    # web on http://localhost:3000, API on http://localhost:8081
docker compose down          # stop; data stays in the "dbdata" volume
docker compose down -v       # stop and delete the data
```

## API

| Endpoint | Does |
|---|---|
| `GET /api/message` | `{"message": APP_MESSAGE, "version": APP_VERSION}` |
| `GET /api/profiles` | Latest profiles |
| `POST /api/profiles` | Creates a profile: `{"name", "country", "offers", "wants", "about"}` |
| `GET /api/profiles/{id}/matches` | Profiles that teach what `id` wants and want what `id` teaches |
| `GET /livez` | Liveness: 200 while the process runs |
| `GET /readyz` | Readiness: 200 if the database answers, 503 otherwise |

## Configuration (environment variables)

| Variable | Default | Meaning |
|---|---|---|
| `DB_URL` | (required) | `postgresql://user:password@host:5432/db`. In Azure: a Container App **secret** |
| `PORT` | `8080` | Port the API listens on |
| `CORS_ORIGIN` | `http://localhost:3000` | Frontend origin allowed to call the API |
| `APP_MESSAGE` | `Find your tandem partner in Madrid` | Text shown on the page |
| `APP_VERSION` | `dev` | Version shown on the page |

The frontend reads the API URL at runtime from `web/config.js`, so the same files work against any API.

## Good practices applied

- Config from environment variables; no secrets in code or images (the local Compose password is dev-only).
- Multi-stage Dockerfile, pinned base image, dependencies before code (layer cache), non-root user.
- Logs to stdout as JSON; liveness and readiness endpoints.
