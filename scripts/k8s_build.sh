#!/usr/bin/env bash
set -euo pipefail

# ======================================================
#   ☑ Required environment variables
# ======================================================
[ -n "${CLUSTER_NAME:-}" ] || { echo "❌ Missing CLUSTER_NAME"; exit 1; }
[ -n "${CONTROL_PLANE_NODES:-}" ] || { echo "❌ Missing CONTROL_PLANE_NODES"; exit 1; }
[ -n "${WORKER_NODES:-}" ] || { echo "❌ Missing WORKER_NODES"; exit 1; }
[ -n "${K3D_HTTP_PORT:-}" ] || { echo "❌ Missing K3D_HTTP_PORT"; exit 1; }
[ -n "${K3D_HTTPS_PORT:-}" ] || { echo "❌ Missing K3D_HTTPS_PORT"; exit 1; }
[ -n "${K3S_VER:-}" ] || { echo "❌ Missing K3S_VER"; exit 1; }
[ -n "${CONTAINER_REGISTRY_NAME:-}" ] || { echo "❌ Missing CONTAINER_REGISTRY_NAME"; exit 1; }
[ -n "${CONTAINER_REGISTRY_PORT:-}" ] || { echo "❌ Missing CONTAINER_REGISTRY_PORT"; exit 1; }
[ -n "${CONTAINER_REGISTRY_LOCAL_PORT:-}" ] || { echo "❌ Missing CONTAINER_REGISTRY_LOCAL_PORT"; exit 1; }

# Optional host aliases
# Must be in format: "IP:hostname[,hostname2,...]"
HOST_ALIAS_FLAG="${HOST_ALIAS_FLAG:-}"

# ======================================================
#   ☑ Create temporary registry config
# ======================================================
REG_CONFIG=$(mktemp)
cat <<EOF > "$REG_CONFIG"
mirrors:
  "localhost:${CONTAINER_REGISTRY_LOCAL_PORT}":
    endpoint:
      - "http://${CONTAINER_REGISTRY_NAME}:${CONTAINER_REGISTRY_PORT}"
configs:
  "${CONTAINER_REGISTRY_NAME}:${CONTAINER_REGISTRY_PORT}":
    tls:
      insecure_skip_verify: true
  "localhost:${CONTAINER_REGISTRY_LOCAL_PORT}":
    tls:
      insecure_skip_verify: true
EOF

# ======================================================
#   ☑ Create cluster if missing
# ======================================================
if ! k3d cluster list | grep -q "^${CLUSTER_NAME}"; then
    echo -e "\n🧩 Creating new K3d cluster: ${CLUSTER_NAME}..."

    # Build base k3d CLI args
    CMD_ARGS=(
        "cluster" "create" "${CLUSTER_NAME}"
        "--servers" "${CONTROL_PLANE_NODES}"
        "--agents" "${WORKER_NODES}"
        "--image" "rancher/k3s:${K3S_VER}"
        "--port" "${K3D_HTTP_PORT}:80@loadbalancer"
        "--port" "${K3D_HTTPS_PORT}:443@loadbalancer"
        "--registry-config" "$REG_CONFIG"
        "--wait"
    )

    # Add host aliases correctly (split by comma, no spaces)
    if [ -n "${HOST_ALIAS_FLAG}" ]; then
        IFS=',' read -ra ALIAS_ARRAY <<< "$HOST_ALIAS_FLAG"
        for alias in "${ALIAS_ARRAY[@]}"; do
            # Validate basic format IP:hostname
            if [[ "$alias" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+:.+ ]]; then
                CMD_ARGS+=( "--host-alias" "$alias" )
            else
                echo "⚠️ Skipping invalid host-alias: $alias"
            fi
        done
    fi

    # Run k3d with all args
    k3d "${CMD_ARGS[@]}"
    echo -e "✅ Cluster ${CLUSTER_NAME} created."
else
    echo -e "✅ Cluster ${CLUSTER_NAME} already exists."
fi

# ======================================================
#   ☑ Cleanup temporary registry config
# ======================================================
rm -f "$REG_CONFIG"

# ======================================================
#   ☑ Show cluster info
# ======================================================
echo -e "\n🔍 Cluster info:"
k3d cluster list | grep "^${CLUSTER_NAME}" || true
