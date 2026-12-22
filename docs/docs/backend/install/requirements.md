---
sidebar_position: 1
---

# Requirements

## Hardware

- **OS:** Recommended Linux 64-bit operating system (Fedora, Debian, Ubuntu, etc.).
    - Non-Linux operating systems may work, but are not officially supported. They also tend to provide a poor Docker
      experience.
- **RAM:** minimum 1GB, recommended 2GB.
- **CPU:** minimum 2 cores, recommended 4 cores.
    - Supported platforms are `amd64` and `arm64`.
- **Storage:** Recommended Unix-compatible filesystem (Ext4, ZFS, etc.) and no network file systems (NFS, SMB, etc.).
  Minimum 10GB free disk space.
    - We recommend using an SSD for better performance especially for the database volume.

## Software

Cliq requires [Docker](https://docs.docker.com/engine/install/)
and [Docker Compose](https://docs.docker.com/compose/install/).

:::note
Cliq requires the command `docker compose`; the similarly named `docker-compose`
is [deprecated](https://docs.docker.com/retired/#docker-compose-v1-replaced-by-compose-v2) and is **not** supported.
:::
