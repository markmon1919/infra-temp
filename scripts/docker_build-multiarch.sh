#!/usr/bin/env bash
set -euo pipefail

# ======================================================
# 🧩 Load environment variables
# ======================================================
set -a
source ./.env
set +a

# ========================================
# 🧩 CLI Colors
# ========================================
GREEN='\033[0;32m'
CYAN='\033[0;36m'
YELLOW='\033[1;33m'
ORANGE='\033[38;5;208m'
PURPLE='\033[0;35m'
BLUE='\033[94m'
RED='\033[0;31m'
LRED='\033[91m'
RES='\033[0m'

# ======================================================
# 🧩 Detect host platform and ensure QEMU is ready
# ======================================================
HOST_ARCH="$(uname -m)"
if [ "$HOST_ARCH" != "arm64" ] && [ "$HOST_ARCH" != "aarch64" ]; then
    echo -e "\\n⚙️  Ensuring QEMU multi-arch emulation is enabled..."
    if ! docker run --rm --privileged multiarch/qemu-user-static --reset -p yes > /dev/null 2>&1; then
        echo "❌ Failed to register QEMU multiarch support. Are you running Docker with --privileged?"
        exit 1
    fi
    echo "✅ QEMU multi-arch support initialized."

    # Verify ARM emulation
    if docker run --rm --platform linux/arm64 alpine uname -m | grep -q "aarch64"; then
        echo "✅ Verified ARM64 emulation works."
    else
        echo "❌ ARM64 emulation test failed!"
        exit 1
    fi
fi

: "${OS:=linux}"
: "${ARCH:=arm64}"  # Always prefer arm64 as target for local verification
: "${CONTAINER_REGISTRY_NAME:=registry-store}"
: "${CONTAINER_REGISTRY_LOCAL_PORT:=5001}"

PLATFORM="${OS}/${ARCH}"

case "$HOST_ARCH" in
    aarch64|arm64)  arch_color="${ORA}${HOST_ARCH}${RES}" ;;
    x86_64|amd64)   arch_color="${MAG}${HOST_ARCH}${RES}" ;;
    *)  arch_color="${RED}${HOST_ARCH}${RES}" ;;
esac

echo -e "\\n🧠 Using target platform: ${GRE}${PLATFORM}${RES}"
echo -e "🏗️  Host architecture: ${arch_color} | ${LRED}${HOSTNAME}${RES}\\n"

# ======================================================
# 🧩 Ensure Buildx builder exists and running
# ======================================================
if docker buildx ls | grep -q "^multiarch"; then
    echo "🔁 Reusing existing Buildx builder 'multiarch'."
else
    echo "🔧 Creating Buildx builder 'multiarch'..."
    docker buildx create --name multiarch --driver docker-container --driver-opt network=${GIT_REPO}_docker-network --use
fi

docker buildx inspect multiarch --bootstrap > /dev/null
echo "✅ Buildx builder 'multiarch' is ready."

# ======================================================
# 🧩 Start local registry BEFORE pushing
# ======================================================
if ! docker ps --format '{{.Names}}' | grep -q "$CONTAINER_REGISTRY_NAME"; then
    echo "🚀 Starting local registry on port ${CONTAINER_REGISTRY_LOCAL_PORT}..."
    docker compose --profile container-registry up -d
    echo "⏳ Waiting for registry to respond..."
    until curl -fsSL "http://localhost:${CONTAINER_REGISTRY_LOCAL_PORT}/v2/_catalog" > /dev/null 2>&1; do
        sleep 1
    done
    echo "✅ Registry is ready."
else
    echo "✅ Registry '${CONTAINER_REGISTRY_NAME}' already running."
fi

# ======================================================
# 🧩 Build and load local image (single arch for host)
# ======================================================
echo -e "\\n🏗️  Building single-arch image locally for ${GRE}${PLATFORM}${RES} (for quick test)..."
docker buildx bake \
    --file docker-compose.yaml \
    --set "*.platform=${PLATFORM}" \
    --load

# ======================================================
# 🧩 Push multi-arch images to local registry
# ======================================================
echo -e "\\n📤 Building and pushing multi-arch images (${ORA}arm64${RES} + ${MAG}amd64${RES}) to local registry..."

# Detect concurrency flag (Buildx version compatibility)
if docker buildx bake --help 2>&1 | grep -q -- "--builder-concurrency"; then
    PARALLEL_FLAG="--builder-concurrency 2"
else
    PARALLEL_FLAG=""
fi

docker buildx bake \
  --file docker-compose.yaml \
  --set "*.platform=linux/arm64,linux/amd64" \
  --set "*.push=true" \
  ${PARALLEL_FLAG}

# ======================================================
# 🧩 Verify that registry contains pushed images
# ======================================================
echo -e "\\n📋 Checking registry catalog..."
curl -fsSL "http://localhost:${CONTAINER_REGISTRY_LOCAL_PORT}/v2/_catalog" | jq || true

# ======================================================
# 🐳 Push multiarch images to Docker Hub
# ======================================================
echo -e "\\n${CYN}============================================${RES}"
echo -e "🐳 Build & Push multiarch ${ORA}ARM64${RES}/${MAG}AMD64${RES} images (${BLU}Docker Hub${RES})"
echo -e "${CYN}============================================${RES}"
# Login (non-interactive, using token/password in env)
if [[ -z "$DOCKERHUB_USER" || -z "$DOCKERHUB_TOKEN" || -z "$DOCKERHUB_REPO" ]]; then
    echo -e "❌ Missing Docker Hub env vars! Set DOCKERHUB_USER, DOCKERHUB_TOKEN, DOCKERHUB_REPO"
    exit 1
fi

echo "$DOCKERHUB_TOKEN" | docker login -u "$DOCKERHUB_USER" --password-stdin

create_dockerhub_repo_if_missing() {
    local repo_name="$1"
    local username="$DOCKERHUB_USER"
    local token="$DOCKERHUB_TOKEN"

    echo -e "🔎 Checking if Docker Hub repo exists: ${GRE}${username}/${repo_name}${RES}"

    # Check if repo exists
    HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" \
        -H "Authorization: JWT ${token}" \
        "https://hub.docker.com/v2/repositories/${username}/${repo_name}/")

    if [[ "$HTTP_CODE" == "200" ]]; then
        echo -e "✅ Repo exists: ${GRE}${username}/${repo_name}${RES}"
        return
    fi

    echo -e "📌 Repo does not exist. Creating: ${YEL}${username}/${repo_name}${RES}"
    CREATE_CODE=$(curl -s -o /dev/null -w "%{http_code}" \
        -X POST "https://hub.docker.com/v2/repositories/" \
        -H "Authorization: JWT ${token}" \
        -H "Content-Type: application/json" \
        -d "{
            \"name\": \"${repo_name}\",
            \"namespace\": \"${username}\",
            \"description\": \"Auto-created by registry script\",
            \"full_description\": \"Automatically created repository for ${repo_name}\",
            \"is_private\": true
        }")

    if [[ "$CREATE_CODE" == "201" ]]; then
        echo -e "🎉 Repo created successfully: ${GRE}${username}/${repo_name}${RES}"
    else
        echo -e "❌ Failed to create repo (HTTP ${CREATE_CODE}). Check credentials."
        exit 1
    fi
}

create_dockerhub_repo_if_missing ${DOCKERHUB_REPO}

docker tag localhost:${CONTAINER_REGISTRY_LOCAL_PORT}/${CONTAINER_REGISTRY_NAME}:latest-arm64 \
    ${DOCKERHUB_USER}/${DOCKERHUB_REPO}:arm64
docker tag localhost:${CONTAINER_REGISTRY_LOCAL_PORT}/${CONTAINER_REGISTRY_NAME}:latest-amd64 \
    ${DOCKERHUB_USER}/${DOCKERHUB_REPO}:amd64

docker push ${DOCKERHUB_USER}/${DOCKERHUB_REPO}:arm64
docker push ${DOCKERHUB_USER}/${DOCKERHUB_REPO}:amd64

docker buildx imagetools create \
    -t ${DOCKERHUB_USER}/${DOCKERHUB_REPO}:latest \
    localhost:${CONTAINER_REGISTRY_LOCAL_PORT}/${CONTAINER_REGISTRY_NAME}:latest-arm64 \
    localhost:${CONTAINER_REGISTRY_LOCAL_PORT}/${CONTAINER_REGISTRY_NAME}:latest-amd64
# Verify remote manifest
echo -e "\\n🌐 Inspecting remote Docker Hub manifest..."
docker buildx imagetools inspect ${DOCKERHUB_USER}/${DOCKERHUB_REPO}:latest

echo -e "\\n✅ Docker Hub multi-arch image pushed successfully!"

# ======================================================
# 🧩 Verify pulled image architecture preference
# ======================================================
REGISTRY_IMG="localhost:${CONTAINER_REGISTRY_LOCAL_PORT}/${CONTAINER_REGISTRY_NAME}:latest"

echo -e "\\n📦 Pulling image manifest for verification..."
docker buildx imagetools inspect "${REGISTRY_IMG}" || true

echo -e "\\n🐳 Pulling ARM64 variant for local verification..."
docker pull --platform="${PLATFORM}" "${REGISTRY_IMG}"

echo -e "\\n🔍 Verifying architecture by running uname -m inside container..."
docker run --rm --platform="${PLATFORM}" "${REGISTRY_IMG}" uname -m || true

# ======================================================
# ✅ Done
# ======================================================
echo -e "\\n🧾 Final verification manifest:"
docker buildx imagetools inspect "${REGISTRY_IMG}" | grep -E "Platform|Digest" || true

echo -e "\\n🎉 All done! ${REGISTRY_IMG} built, pushed, and verified for ${PLATFORM}\\n"

# sudo ln -sf "$(pwd)/registry.sh" /usr/local/bin/registry
# sudo chmod +x "$(pwd)/registry.sh"
# registry
