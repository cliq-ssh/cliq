# Deployment

Docker Compose is the only officially supported deployment method. Official
deployments must run behind a reverse proxy such as Caddy, Nginx, or Traefik.
Other deployment methods may work, but are not officially supported,
documented, or tested.

Each release also includes a runnable backend JAR. The JAR is a release
artifact; running it outside Docker Compose is not a supported deployment
method.

PostgreSQL is the only supported database. The example below runs the backend
and PostgreSQL in Compose and binds the backend port to localhost so a proxy
running on the host can reach it without exposing the application directly to
the internet.

## Docker Compose

Create a deployment directory and save this as `compose.yaml`:

```yaml title="compose.yaml"
services:
    backend:
        image: ghcr.io/cliq-ssh/backend:${BACKEND_IMAGE_TAG:-edge}
        restart: unless-stopped
        env_file: .env
        environment:
            POSTGRES_HOST: db
            POSTGRES_PORT: "5432"
        ports:
            - "127.0.0.1:8080:8080"
        depends_on:
            db:
                condition: service_healthy

    db:
        image: postgres:19.0-alpine
        restart: unless-stopped
        environment:
            POSTGRES_USER: ${POSTGRES_USER:?Set POSTGRES_USER in .env}
            POSTGRES_PASSWORD: ${POSTGRES_PASSWORD:?Set POSTGRES_PASSWORD in .env}
            POSTGRES_DB: ${POSTGRES_DB:?Set POSTGRES_DB in .env}
        volumes:
            - postgres-data:/var/lib/postgresql
        healthcheck:
            test: [ "CMD-SHELL", "pg_isready -U \"$${POSTGRES_USER}\" -d \"$${POSTGRES_DB}\"" ]
            interval: 10s
            timeout: 3s
            retries: 5

volumes:
    postgres-data:
```

Set `BACKEND_IMAGE_TAG` to a published backend image tag in `.env`. The
`edge` tag is useful for trying current development builds; for a stable
deployment, use the tag for the release you intend to run. The default image
uses the Debian-based variant; an Alpine variant is also published with the
`-alpine` suffix.

Create `.env` alongside `compose.yaml`. Use the
[configuration reference](./configuration.md) to set the backend options you
need. At minimum, set a unique `JWT_SECRET` and the PostgreSQL user, password,
and database name. Use strong, private values for all credentials; do not
reuse development credentials or commit deployment secrets to source control.

Start the services with:

```bash
docker compose up -d
```

The named PostgreSQL volume persists database files when containers are
recreated. Back up the database volume or database contents as part of your
deployment's backup plan.

## Reverse proxy

For Caddy installed on the host, add a site like this to its Caddyfile,
replacing the example hostname with your domain:

```caddyfile
api.cliq.sh {
    reverse_proxy 127.0.0.1:8080
}
```

Caddy provisions HTTPS for the hostname and proxies requests to the
localhost-only backend port. Ensure DNS for the hostname points to the proxy
and that the proxy can receive external HTTP and HTTPS traffic. If Caddy runs
in a container instead, connect it to the backend's Docker network and proxy
to `backend:8080` rather than its own `127.0.0.1`.

The backend is configured to honor forwarded request headers from a proxy.
Keep the backend port private and only trust forwarded headers supplied by
your own proxy. Nginx and Traefik can also be used, but their configurations
are not covered here.
