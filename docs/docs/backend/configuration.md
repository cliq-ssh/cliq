# Configuration

The backend reads environment variables from `.env` or `.env.local` when
running locally, and from the container environment when deployed.

## General and authentication

| Variable                           | Default                | Purpose and guidance                                                                                                                                   |
|------------------------------------|------------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------|
| `TZ`                               | No application default | Time zone for the process. The repository development environment uses `Europe/Berlin`; choose the appropriate zone for your deployment.               |
| `DEBUG`                            | `false`                | Enables debug mode. Leave disabled for normal deployments.                                                                                             |
| `OPENAPI_ENABLED`                  | `false`                | Enables the OpenAPI documentation endpoints (`/api/openapi`, `/api/openapi/swagger-ui`, and `/api/openapi/scalar`). The development `.env` enables it. |
| `RATE_LIMITS_ENABLED`              | `true`                 | Enables rate limits on authentication endpoints. Disabling it removes those configured limits.                                                         |
| `LOG_LEVEL_ROOT`                   | `info`                 | Root logging level.                                                                                                                                    |
| `ENABLE_LOCAL_AUTH`                | `true`                 | Enables local username/password authentication.                                                                                                        |
| `ENABLE_LOCAL_REGISTRATION`        | `true`                 | Enables local account registration. This setting applies to local authentication.                                                                      |
| `JWT_SECRET`                       | No default (required)  | Secret used to sign tokens. Generate a strong, unique secret and keep it private.                                                                      |
| `JWT_ACCESS_TOKEN_EXPIRES_MINUTES` | `10`                   | Access-token lifetime in minutes.                                                                                                                      |
| `JWT_REFRESH_TOKEN_EXPIRES_DAYS`   | `30`                   | Refresh-token lifetime in days.                                                                                                                        |

## OIDC

:::warning
The backend supports OIDC, but the current Cliq frontend does **not** support
OIDC login. Enabling OIDC in the backend alone therefore does not enable OIDC
sign-in in that frontend.
:::

| Variable                              | Default                | Purpose and guidance                                                                                 |
|---------------------------------------|------------------------|------------------------------------------------------------------------------------------------------|
| `OIDC_ENABLED`                        | `false`                | Enables the backend OIDC provider. The repository development `.env` enables it for its local setup. |
| `OIDC_AUTH_EXCHANGE_DURATION_SECONDS` | `60`                   | Lifetime of a short-lived OIDC authentication exchange code, in seconds.                             |
| `OIDC_ISSUER_URI`                     | Empty                  | Issuer URL for the OIDC provider. The backend must be able to reach it.                              |
| `OIDC_CLIENT_ID`                      | Empty                  | Client ID registered with the OIDC provider.                                                         |
| `OIDC_CLIENT_SECRET`                  | Empty                  | Client secret for that registration. Treat it as a secret.                                           |
| `OIDC_SCOPES`                         | `openid,profile,email` | Comma-separated OIDC scopes.                                                                         |

## PostgreSQL

PostgreSQL is required. In the docker compose deployment,
[`POSTGRES_HOST`](/docs/backend/install/deployment.mdx) must be `db`, the compose
service name.

| Variable            | Default               | Purpose and guidance                                                                  |
|---------------------|-----------------------|---------------------------------------------------------------------------------------|
| `POSTGRES_HOST`     | No default (required) | PostgreSQL hostname. Set to `db` for the Compose example.                             |
| `POSTGRES_PORT`     | No default (required) | PostgreSQL port. The Compose example uses `5432`.                                     |
| `POSTGRES_USER`     | No default (required) | Database user; also used to initialize the PostgreSQL container.                      |
| `POSTGRES_PASSWORD` | No default (required) | Database password; also used to initialize the PostgreSQL container. Keep it private. |
| `POSTGRES_DB`       | No default (required) | Application database name; also used to initialize the PostgreSQL container.          |

## Email

Configuring a mail server is strongly recommended, but technically optional.
Without working email delivery, features that send email (such as account
verification) cannot deliver their messages and accounts are automatically verified on registration.

| Variable         | Default     | Purpose and guidance                                                                |
|------------------|-------------|-------------------------------------------------------------------------------------|
| `MAIL_ENABLED`   | `false`     | Enables mail support. The development `.env` enables it for its local mail service. |
| `MAIL_FROM`      | `null`      | Sender email address.                                                               |
| `MAIL_FROM_NAME` | `null`      | Display name for the sender.                                                        |
| `MAIL_HOST`      | `localhost` | SMTP server hostname.                                                               |
| `MAIL_PORT`      | `25`        | SMTP server port. Use the port required by your mail provider.                      |
| `MAIL_USERNAME`  | Empty       | SMTP username, if required.                                                         |
| `MAIL_PASSWORD`  | Empty       | SMTP password, if required. Keep it private.                                        |
| `MAIL_AUTH`      | `false`     | Enables SMTP authentication. Enable it when required by the provider.               |
| `MAIL_STARTTLS`  | `false`     | Enables SMTP STARTTLS. Configure it to match the provider's requirements.           |
