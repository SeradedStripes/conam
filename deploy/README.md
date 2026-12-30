# Deploy

- Conam is intended to be deployed via Cairn (see the root README).
- This Compose file is the Cairn app definition and a local smoke-test stack.

```sh
docker compose -f deploy/compose.yaml up -d
```

- The web panel listens on port `8080` inside the container.
- `CONAM_HOST_PORT` sets the host port (default `8080`).
- `CONAM_DATABASE_URL` is reserved for the PostgreSQL connection string.
- The app does not connect to a database yet.
- Data lives in the `conam-data` volume, mounted at `/var/lib/conam`.

## Images

- CI publishes `ghcr.io/seradedstripes/conam` on `v*` tags (version tag + `latest`).
- Images target `linux/amd64`, Alpine-based.
- Conam is built static + `-prod`, so embedded files ship inside the binary.
