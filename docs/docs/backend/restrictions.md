---
sidebar_position: 3
---

# Restrictions

- Docker Compose is the only officially supported deployment method.
- Official deployments must run behind a reverse proxy. Direct public access
  to the backend port is not a supported configuration.
- Other deployment methods, including running the release JAR directly, may
  work but are not officially supported, documented, or tested. The JAR is
  still included with each release.
- PostgreSQL is the only supported database.
- OIDC is supported by the backend, but not by the current Cliq frontend.
- Mail is optional, but a working mail server is strongly recommended for
  email-based features.
