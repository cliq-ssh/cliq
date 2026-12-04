# cliq backend

## Users

| Username | email          | password | type          |
|----------|----------------|----------|---------------|
| test     | test@cliq.test | Cliq123  | OIDC/Keycloak |

## Gradle usefully commands

## Building the project

Builds the runnable jar file in the `build/libs` directory:

```bash
./gradlew bootJar
```

## Database configuration

Set `DATABASE_URL`, `DATABASE_USERNAME`, and `DATABASE_PASSWORD` to connect to a
database. The JDBC URL selects the database and driver:

| Database   | Example `DATABASE_URL`                  |
|------------|-----------------------------------------|
| PostgreSQL | `jdbc:postgresql://localhost:5432/cliq` |
| H2         | `jdbc:h2:file:./data/cliq`              |
| MariaDB    | `jdbc:mariadb://localhost:3306/cliq`    |
| MySQL      | `jdbc:mysql://localhost:3306/cliq`      |

The local Compose stack remains PostgreSQL-based and maps the generic
`DATABASE_*` settings to the PostgreSQL image's required `POSTGRES_*` variables.

## Linting and formatting

Lints and formats the code also automatically apply all suggested fixes:

```bash
./gradlew detekt --auto-correct
```
