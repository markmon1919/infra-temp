#!/usr/bin/env bash

set -euo pipefail


if [[ -z "${REGISTRY:-}" ]]; then
  echo "Missing <REGISTRY>"
  echo ""
  exit 1
fi

SERVICES=()
while IFS= read -r svc; do
    SERVICES+=("$svc")
done < <(
    awk '
    /^services:/ { in_services=1; next }
    in_services && /^[ ]{2}[A-Za-z0-9._-]+:/ {
        svc=$1; sub(":", "", svc); current=svc
    }
    in_services && /^[ ]{4}build:/ { print current }
    ' ./docker-compose.yaml
)

push_local() {
    # ======================================================
    #   🧩 Start local registry before pushing
    # ======================================================
    if ! docker ps --format '{{.Names}}' | grep -q "$CONTAINER_REGISTRY_NAME"; then
        echo "🚀 Starting local registry on port ${CONTAINER_REGISTRY_LOCAL_PORT}..."
        docker compose --profile container-registry up -d

        echo "⏳ Waiting for registry to respond (with auth)..."
        until curl -u "${CONTAINER_REGISTRY_USERNAME}:${CONTAINER_REGISTRY_PASSWORD}" \
            -fsSL "http://localhost:${CONTAINER_REGISTRY_LOCAL_PORT}/v2/_catalog" >/dev/null 2>&1; do
            sleep 1
        done

        echo "✅ Registry is ready."
    else
        echo "✅ Registry '${CONTAINER_REGISTRY_NAME}' already running."
    fi

    # ======================================================
    #   🔐 Login to local registry
    # ======================================================
    echo -e "\\n🔐 Logging into local registry..."

    if [[ -z "${CONTAINER_REGISTRY_USERNAME:-}" || -z "${CONTAINER_REGISTRY_PASSWORD:-}" ]]; then
        echo "❌ CONTAINER_REGISTRY_USERNAME or CONTAINER_REGISTRY_PASSWORD is missing!"
        exit 1
    fi

    if echo "$CONTAINER_REGISTRY_PASSWORD" | docker login \
        "localhost:${CONTAINER_REGISTRY_LOCAL_PORT}" \
        -u "${CONTAINER_REGISTRY_USERNAME}" --password-stdin | grep -q "Succeeded"; then
        echo "✅ Local registry login successful."
    else
        echo "❌ Failed login to local registry"
        exit 1
    fi

    # ======================================================
    #   🧩 Push image to local registry
    # ======================================================
    echo -e "\\n${CYN}============================================${RES}"
    echo -e "🐳 Build & Push ${arch_color} image (${LRED}Local Registry${RES})"
    echo -e "${CYN}============================================${RES}"

    for svc in "${SERVICES[@]}"; do
        echo -e "\\n🚀 ${WHTE}Service: ${YEL}$svc${RES}"
        docker buildx bake \
            --file ./docker-compose.yaml \
            --set "${svc}.platform=linux/${ARCH}" \
            --set "${svc}.tags=localhost:${CONTAINER_REGISTRY_LOCAL_PORT}/${svc}:${TAG}-${ARCH}" \
            --set "${svc}.push=true"
    done

    # ======================================================
    #   🧩 Verify that registry contains pushed images
    # ======================================================
    echo -e "\\n📋 Checking registry catalog..."
    curl -u "${CONTAINER_REGISTRY_USERNAME}:${CONTAINER_REGISTRY_PASSWORD}" \
        -fsSL "http://localhost:${CONTAINER_REGISTRY_LOCAL_PORT}/v2/_catalog" | jq
}

push_dockerhub(){
    # ======================================================
    #   🐳 Push (arm64/amd64) images to Docker Hub
    # ======================================================
    echo -e "\\n${CYN}============================================${RES}"
    echo -e "🐳 Build & Push ${ORA}ARM64${RES}/${MAG}AMD64${RES} images (${BLU}Docker Hub${RES})"
    echo -e "${CYN}============================================${RES}"
    # Login (non-interactive, using token/password in env)
    if [[ -z "$DOCKERHUB_USER" || -z "$DOCKERHUB_TOKEN" || -z "$DOCKERHUB_REPO" ]]; then
        echo -e "❌ Missing Docker Hub env vars! Set DOCKERHUB_USER, DOCKERHUB_TOKEN, DOCKERHUB_REPO"
        exit 1
    fi

    if echo "$DOCKERHUB_TOKEN" | docker login -u "$DOCKERHUB_USER" --password-stdin | grep -q "Succeeded"; then
        echo -e "🐳 ${BLU}Docker Hub${RES} Login ${GRE}Success!${RES}"
    else
        echo "❌ Incorrect Docker Hub login credentials."
        exit 1
    fi

    for svc in "${SERVICES[@]}"; do
        echo -e "\\n${WHTE}Processing service:${RES} ${YEL}${svc}${RES}"

        local local_img="localhost:${CONTAINER_REGISTRY_LOCAL_PORT}/${svc}:${TAG}-${ARCH}"

        local hub_img="${DOCKERHUB_REPO}:${svc}-${ARCH}"
        local hub_env="${DOCKERHUB_REPO}:${svc}-${TAG}"

        if ! docker image inspect "${local_img}" > /dev/null 2>&1; then
            echo -e "${RED}❌ Local ${ARCH} image not found: ${local_img}${RES}"
            exit 1
        fi
        # Build other arch
        local other_arch=""
        if [[ "$ARCH" == "arm64" ]]; then
            other_arch="amd64"
            other_arch_color="${MAG}${other_arch}${RES}"
        else
            other_arch="arm64"
            other_arch_color="${ORA}${other_arch}${RES}"
        fi

        echo -e "\\n${CYN}============================================${RES}"
        echo -e "🐳 Building other arch ${other_arch_color} image"
        echo -e "${CYN}============================================${RES}"

        docker buildx bake \
            --file ./docker-compose.yaml \
            --set "${svc}.platform=linux/${other_arch}" \
            --set "${svc}.tags=other-arch/${svc}:${TAG}-${other_arch}"

        local local_other_img="other-arch/${svc}:${TAG}-${other_arch}"
        local hub_other_img="${DOCKERHUB_REPO}:${svc}-${other_arch}"

        if ! docker image inspect "${local_other_img}" > /dev/null 2>&1; then
            echo -e "${RED}❌ Other arch ${other_arch} image not found: ${local_other_img}${RES}"
            exit 1
        fi
        
        echo "🔖 Tagging local -> hub:"
        docker tag "${local_img}" "${hub_img}"
        docker tag "${local_other_img}" "${hub_other_img}"

        echo "📤 Pushing ${hub_img} ..."
        docker push "${hub_img}"
        
        echo "📤 Pushing ${hub_other_img} ..."
        docker push "${hub_other_img}"

        echo -e "\\n🌍 Creating multi-arch manifest ${hub_env} ..."
        docker buildx imagetools create -t "${hub_env}" "${hub_img}" "${hub_other_img}"

        echo -e "\\n🔍 Inspecting manifest ${hub_env} ..."
        docker buildx imagetools inspect "${hub_env}" || true
        # Delete local images
        docker rmi "${local_other_img}" "${hub_img}" "${hub_other_img}" "${hub_env}" || true
    done

    echo -e "\\n✅ ${BLU}Docker Hub${RES} images pushed successfully!"  
}


if [[ "$REGISTRY" == "local" ]]; then
    push_local
fi

if [[ "$REGISTRY" == "dockerhub" ]]; then
    push_dockerhub
fi

# ======================================================
#   🧩 Verify pulled image architecture preference
# ======================================================
echo -e "\\n📦 Pulling image manifest for verification..."
REGISTRY_IMG="localhost:${CONTAINER_REGISTRY_LOCAL_PORT}/${CONTAINER_REGISTRY_NAME}:${TAG}-${ARCH}"
REGISTRY_IMG_OTHER=$(docker ps | grep "$CONTAINER_REGISTRY_NAME" | awk '{print $2}')
FINAL_IMG="$REGISTRY_IMG"

echo "🔍 Checking if primary image exists: $REGISTRY_IMG"

if ! docker buildx imagetools inspect "$REGISTRY_IMG" >/dev/null 2>&1; then
    echo "⚠️ Primary image not found. Trying fallback image: $REGISTRY_IMG_OTHER"

    if docker buildx imagetools inspect "$REGISTRY_IMG_OTHER" >/dev/null 2>&1; then
        FINAL_IMG="$REGISTRY_IMG_OTHER"
        echo "✅ Using fallback image: $FINAL_IMG"
    else
        echo "❌ No valid image found (primary or fallback)."
        exit 1
    fi
else
    echo "✅ Primary image found: $REGISTRY_IMG"
fi

# echo -e "\\n🐳 Pulling ${arch_color} variant for local verification..."
# docker tag "${REGISTRY_IMG}" "${REGISTRY_IMG}-tmp" --platform="linux/${ARCH}" "${REGISTRY_IMG}"
# docker pull --platform="linux/${ARCH}" "${REGISTRY_IMG}"

# Verify architecture
echo -e "\n🔍 Verifying architecture by running uname -m inside container..."
VERIFY_IMG_ARCH=$(docker run --rm --platform="linux/${ARCH}" "$FINAL_IMG" uname -m 2>/dev/null || echo "unknown")
# Normalize values
case "$VERIFY_IMG_ARCH" in
    aarch64|arm64)
        VERIFY_IMG_ARCH="arm64"
        verify_arch_color="${ORA}${VERIFY_IMG_ARCH}${RES}" ;;
    x86_64|amd64)
        VERIFY_IMG_ARCH="amd64"
        verify_arch_color="${MAG}${VERIFY_IMG_ARCH}${RES}" ;;
esac

echo -e "Expected Architecture: ${arch_color}"
echo -e "Pulled Container <uname -m>: ${verify_arch_color}"
# Check match
if [[ "$VERIFY_IMG_ARCH" != "$ARCH" ]]; then
    echo -e "❌ Architecture mismatch!"
    echo -e "   Expected: ${arch_color}"
    echo -e "   Got:      ${verify_arch_color}"
    exit 1
fi

echo -e "✅ Architecture verified: ${verify_arch_color}"

# ======================================================
#   ✅ Done
# ======================================================
echo -e "\\n🧾 Final verification manifest:"
docker buildx imagetools inspect "${FINAL_IMG}" | grep -E "Platform|Digest" || true
echo -e "\\n🎉 All done! ${FINAL_IMG} built, pushed, and verified.\\n"
