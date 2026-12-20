# Configuration

The backend reads environment variables from `.env` or `.env.local` when
running locally, and from the container environment when deployed. The
repository's `backend/.env` is configured for development; its values are not
production defaults. Replace development credentials, local addresses, and
mail settings before deployment.

## General and authentication

| Variable                           | Purpose and guidance                                                                                                                                                        |
|------------------------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `TZ`                               | Time zone for the process. The repository development environment uses `Europe/Berlin`; choose the appropriate zone for your deployment.                                    |
| `DEBUG`                            | Enables debug mode. Defaults to `false`; leave disabled for normal deployments.                                                                                             |
| `OPENAPI_ENABLED`                  | Enables the OpenAPI documentation endpoints (`/api/openapi`, `/api/openapi/swagger-ui`, and `/api/openapi/scalar`). Defaults to `false`; the development `.env` enables it. |
| `RATE_LIMITS_ENABLED`              | Enables rate limits on authentication endpoints. Defaults to `true`; disabling it removes those configured limits.                                                          |
| `LOG_LEVEL_ROOT`                   | Root logging level. Defaults to `info`.                                                                                                                                     |
| `ENABLE_LOCAL_AUTH`                | Enables local username/password authentication. Defaults to `true`.                                                                                                         |
| `ENABLE_LOCAL_REGISTRATION`        | Enables local account registration. Defaults to `true`; this setting applies to local authentication.                                                                       |
| `JWT_SECRET`                       | Secret used to sign tokens. Required; generate a strong, unique secret and keep it private.                                                                                 |
| `JWT_ACCESS_TOKEN_EXPIRES_MINUTES` | Access-token lifetime in minutes. Defaults to `10`.                                                                                                                         |
| `JWT_REFRESH_TOKEN_EXPIRES_DAYS`   | Refresh-token lifetime in days. Defaults to `30`.                                                                                                                           |

## OIDC

The backend supports OIDC, but the current Cliq frontend does **not** support
OIDC login. Enabling OIDC in the backend alone therefore does not enable OIDC
sign-in in that frontend.

| Variable             | Purpose and guidance                                                                                                      |
|----------------------|---------------------------------------------------------------------------------------------------------------------------|
| `OIDC_ENABLED`       | Enables the backend OIDC provider. Defaults to `false`; the repository development `.env` enables it for its local setup. |
| `OIDC_ISSUER_URI`    | Issuer URL for the OIDC provider. The backend must be able to reach it.                                                   |
| `OIDC_CLIENT_ID`     | Client ID registered with the OIDC provider.                                                                              |
| `OIDC_CLIENT_SECRET` | Client secret for that registration. Treat it as a secret.                                                                |
| `OIDC_SCOPES`        | Comma-separated OIDC scopes. The development configuration uses `openid,profile,email`.                                   |

## PostgreSQL

PostgreSQL is required. In the Compose example,
[`POSTGRES_HOST`](./deployment.md#docker-compose) must be `db`, the Compose
service name.

| Variable            | Purpose and guidance                                                                  |
|---------------------|---------------------------------------------------------------------------------------|
| `POSTGRES_HOST`     | PostgreSQL hostname. Set to `db` for the Compose example.                             |
| `POSTGRES_PORT`     | PostgreSQL port. The Compose example uses `5432`.                                     |
| `POSTGRES_USER`     | Database user; also used to initialize the PostgreSQL container.                      |
| `POSTGRES_PASSWORD` | Database password; also used to initialize the PostgreSQL container. Keep it private. |
| `POSTGRES_DB`       | Application database name; also used to initialize the PostgreSQL container.          |

## Email

Configuring a mail server is strongly recommended, but technically optional.
Without working email delivery, features that send email (such as account
verification) cannot deliver their messages.

| Variable         | Purpose and guidance                                                                                     |
|------------------|----------------------------------------------------------------------------------------------------------|
| `MAIL_ENABLED`   | Enables mail support. Defaults to `false`; the development `.env` enables it for its local mail service. |
| `MAIL_FROM`      | Sender email address.                                                                                    |
| `MAIL_FROM_NAME` | Display name for the sender.                                                                             |
| `MAIL_HOST`      | SMTP server hostname. Defaults to `localhost`.                                                           |
| `MAIL_PORT`      | SMTP server port. Defaults to `25`; use the port required by your mail provider.                         |
| `MAIL_USERNAME`  | SMTP username, if required.                                                                              |
| `MAIL_PASSWORD`  | SMTP password, if required. Keep it private.                                                             |
| `MAIL_AUTH`      | Enables SMTP authentication. Defaults to `false`; enable it when required by the provider.               |
| `MAIL_STARTTLS`  | Enables SMTP STARTTLS. Defaults to `false`; configure it to match the provider's requirements.           |

## Development-only Keycloak settings

These variables are used by the Keycloak service in the backend repository's
development Compose setup. They are not consumed by the backend application
or needed by the minimal deployment example.

| Variable           | Purpose                                                                                            |
|--------------------|----------------------------------------------------------------------------------------------------|
| `ADMIN_USER`       | Development Keycloak administrator username.                                                       |
| `ADMIN_PASSWORD`   | Development Keycloak administrator password. Do not use this development credential in production. |
| `KEYCLOAK_DB_NAME` | Database name used by the development Keycloak service.                                            |

The Compose example also uses `BACKEND_IMAGE_TAG` to select an image. This is
a Compose substitution variable, not a backend application setting.
