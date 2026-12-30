run:
  v -cc gcc run conam/main.v

fmt:
  v fmt -w conam/

build:
  v -cc gcc conam/main.v

build-oci:
  mkdir -p dist
  v -cc gcc -prod -cflags -static -o dist/conam conam/main.v

test:
  v -cc gcc test conam/
