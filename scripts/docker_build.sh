#!/usr/bin/env bash

set -euo pipefail


if [[ -z "${BUILDER:-}" ]]; then
  echo "Missing <BUILDER>"
  echo ""
  exit 1
fi

# ======================================================
#   🧩 Ensure Buildx builder exists and running
# ======================================================
if ! docker buildx inspect "$BUILDER" > /dev/null 2>&1; then
    echo -e "🔨 ${WHTE}Creating Buildx builder${RES}: ${CYN}${BUILDER}${WHTE}...${RES}"
    # docker buildx create --name "$BUILDER" --driver docker-container --driver-opt network=${GIT_REPO}_docker-network --bootstrap --use
    # docker network create ${GIT_REPO}_docker-network > /dev/null 2>&1 || true
    docker buildx create --name ${BUILDER} --driver docker-container --driver-opt network=host --bootstrap --use > /dev/null
else
    echo -e "🔁 ${WHTE}Reusing existing Buildx builder${RES}: ${CYN}${BUILDER}${RES}"
    docker buildx use ${BUILDER}
fi

docker buildx inspect ${BUILDER} --bootstrap > /dev/null
echo -e "✅ Buildx builder ${CYN}${BUILDER}${RES} is ready\\n."
