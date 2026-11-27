#!/usr/bin/env sh

set -euo pipefail


# Validate required env vars
[ -z "${MYSQL_EXPORTER_USERNAME}" ] && echo "ERROR: MYSQL_EXPORTER_USERNAME is required" && exit 1
[ -z "${MYSQL_EXPORTER_PASSWORD}" ] && echo "ERROR: MYSQL_EXPORTER_PASSWORD is required" && exit 1
[ -z "${MYSQL_HOST}" ] && echo "ERROR: MYSQL_HOST is required" && exit 1
[ -z "${MYSQL_PORT}" ] && echo "ERROR: MYSQL_PORT is required" && exit 1

CONFIG_DIR="/tmp/mysql-exporter"
CONFIG_FILE="${CONFIG_DIR}/.my.cnf"

echo "Generating ${CONFIG_FILE} from environment…"

mkdir -p "${CONFIG_DIR}"

cat <<EOF > "$CONFIG_FILE"
[client]
user=${MYSQL_EXPORTER_USERNAME}
password=${MYSQL_EXPORTER_PASSWORD}
host=${MYSQL_HOST}
port=${MYSQL_PORT}
EOF

chmod 600 "$CONFIG_FILE"

echo "Starting mysqld_exporter…"
exec mysqld_exporter --config.my-cnf="$CONFIG_FILE" ${MYSQLD_EXPORTER_ARGS}
