# Website

This website is built using [Docusaurus](https://docusaurus.io/), a modern static website generator. Local development runs in Docker Compose, with helper scripts in the `dev` directory for running commands in the container.

## Installation

Install Docker and Docker Compose, then run:

```bash
bash dev/install
```

This installs dependencies and starts the development server. To reinstall dependencies later, run `dev/just install`.

## Local Development

The server starts with Docker Compose at [http://localhost:3000](http://localhost:3000) and updates as files change. Use `dev/just` to run the available Just recipes:

```bash
dev/just --list
```

## Build

```bash
dev/just build
```

This command generates static content into the `build` directory and can be served using any static contents hosting service.

## Lint

Run the spell and grammar checks with:

```bash
dev/just lint
```

This runs Vale against the documentation, pages, blog, and Docker deployment README. These checks also run in the `Docs: Checks` GitHub Actions workflow.
