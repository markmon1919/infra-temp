#!/usr/bin/env sh

set -euo pipefail


mkdir -p /auth

# Unset all UI-only variables that start with REGISTRY_
for var in $(env | grep '^REGISTRY_' | cut -d= -f1); do
  unset "$var"
done

# Generate htpasswd from env
if [ -n "${CONTAINER_REGISTRY_USERNAME}" ] && [ -n "${CONTAINER_REGISTRY_PASSWORD}" ]; then
    echo "Generating htpasswd for user: ${CONTAINER_REGISTRY_USERNAME}"
    htpasswd -Bbn "${CONTAINER_REGISTRY_USERNAME}" "${CONTAINER_REGISTRY_PASSWORD}" > /auth/htpasswd
else
    echo "ERROR: CONTAINER_REGISTRY_USERNAME or CONTAINER_REGISTRY_PASSWORD not set!"
    exit 1
fi

exec "$@"
