#!/usr/bin/env bash

set -euo pipefail


echo "Running MySQL Init User script..."

: "${MYSQL_USERNAME:?MYSQL_USERNAME is required}"
: "${MYSQL_PASSWORD:?MYSQL_PASSWORD is required}"
: "${MYSQL_ROOT_PASSWORD:?MYSQL_ROOT_PASSWORD is required}"

if [ "$MYSQL_USERNAME" = "root" ]; then
  echo "MYSQL_USERNAME is root. Skipping user creation."
  exit 0
fi

# Force socket mode (still required)
unset MYSQL_HOST
unset MYSQL_TCP_PORT
export MYSQL_UNIX_PORT=/var/run/mysqld/mysqld.sock

echo "Connecting as root via socket with password"

mysql -u root -p"$MYSQL_ROOT_PASSWORD" <<EOF
CREATE USER IF NOT EXISTS '${MYSQL_USERNAME}'@'%'
  IDENTIFIED BY '${MYSQL_PASSWORD}';

GRANT ALL PRIVILEGES ON *.* TO '${MYSQL_USERNAME}'@'%';
FLUSH PRIVILEGES;
EOF

echo "MySQL user '${MYSQL_USERNAME}' initialized successfully."
