#!/bin/sh
set -eu

data_dir=${CONAM_DATA_DIR:-/var/lib/conam}
mkdir -p "${data_dir}"

exec /usr/local/bin/conam
