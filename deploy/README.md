# Deploy

- Conam is intended to be deployed via Cairn (see the root README).
- This Compose file is the Cairn app definition and a local smoke-test stack.

```sh
docker compose -f deploy/compose.yaml up -d
```

- The web panel listens on port `8080` inside the container.
- `CONAM_HOST_PORT` sets the host port (default `8080`).
- PostgreSQL 17 runs alongside Conam in this Compose file.
- Set `POSTGRES_PASSWORD` before deploying anywhere real (default exists only for local smoke tests).
- Conam connects to it as `postgres://conam@postgres:5432/conam` and waits for it to be healthy.
- Data lives in the `conam-data` and `postgres-data` volumes.

## Images

- CI publishes `ghcr.io/seradedstripes/conam` on `v*` tags (version tag + `latest`).
- Images target `linux/amd64`, Alpine-based.
- Conam is built with `-prod`, so embedded files ship inside the binary.
- The binary links libpq dynamically until the in-house database replaces PostgreSQL.
- The image installs the `libpq` runtime package for that reason.
