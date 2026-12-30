run:
  v -cc gcc run conam/main.v

# Run with the PostgreSQL driver compiled in (needs libpq headers).
run-postgres:
  v -cc gcc -d conam_pg run conam/main.v

fmt:
  v fmt -w conam/

build:
  v -cc gcc conam/main.v

build-oci:
  mkdir -p dist
  v -cc gcc -prod -d conam_pg -o dist/conam conam/main.v

test:
  v -cc gcc test conam/
