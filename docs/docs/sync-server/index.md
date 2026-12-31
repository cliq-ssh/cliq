---
sidebar_position: 0
sidebar_label: Overview
slug: /sync-server
---

# Sync server

The sync server keeps your hosts, identities and keys in step across your devices. You host it
yourself: there is no cliq-run server to sign up for.

## What it stores

Each account has a vault. The app encrypts the vault on your device before uploading it, so the
server stores only encrypted data. Logins use the SRP protocol, so your password is not sent to
the server either. See [what gets synced](/docs/features/sync#what-gets-synced).

The server needs PostgreSQL. Mail is optional, but recommended for account verification.

## Next steps

- [Quickstart](./quickstart.mdx): run the server with Docker Compose in a few minutes.
- [Install](./install/requirements.md): requirements, restrictions, deployment and reverse proxy
  setup for a production server.
- [Configuration](./configuration.md): every environment variable.
- [Sync in the app](/docs/features/sync): connect the app to your server.
