---
sidebar_position: 1
---

# Quickstart

Here is a quick, no-choices path to install the cliq backend on a server.

## Requirements

- A system with at least 1GB of RAM and 2 CPU cores.
- [Docker](https://docs.docker.com/engine/install/) and [Docker Compose](https://docs.docker.com/compose/install/)

> For a more detailed list of requirements, see [Requirements](./install/requirements.md).

## Installation

### Step 1 - Download the required files

Create a directory of your choice (e.g. `./cliq-backend`) and download the following files into it.  
Download [`compose.yaml`](https://github.com/cliq-ssh/cliq/releases/latest/download/compose.yaml) and [
`example.env`](https://github.com/cliq-ssh/cliq/releases/latest/download/example.env) by running the following
commands:

```bash title="Get compose.yaml file"
wget -O compose.yaml https://github.com/cliq-ssh/cliq/releases/latest/download/compose.yaml
```

```bash title="Get .env file"
wget -O .env https://github.com/cliq-ssh/cliq/releases/latest/download/example.env
```

Alternatively, you can download the files from the [latest release](https://github.com/cliq-ssh/cliq/releases/latest),
in that case ensure to rename `example.env` to `.env`.

### Step 2 - Populate the `.env` file with custom values

- Populate `TZ` with your timezone (e.g. `Europe/Berlin`).
- Populate `JWT_SECRET` with a random string of at least 32 characters.
- Populate `POSTGRES_PASSWORD` with a random string of at least 32 characters.

If you want to use email features, populate the mail settings as well.
See [Email-Configuration](./configuration.md#email) for details.

### Step 3 - Start the backend

Run the following command to start the backend:

```bash title="Start the backend"
docker compose up -d
```

### Step 4 - Production deployment

For a production/optimized deployment read the [deployment guide](./install/deployment.md) for more details on how to deploy the backend securely and efficiently on a production server.

An overview for all configuration options can be found in the [configuration reference](./configuration.md).

## App installation and connection

:::info
**TODO:** Add instructions for installing the cliq app and connecting it to the backend.
:::
