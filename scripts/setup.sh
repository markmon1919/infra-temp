#!/usr/bin/env bash

set -euo pipefail


# ==================================================
# REQUIRED VARS
# ==================================================
: "${TIMEZONE:?TIMEZONE not set}"
: "${ARCH:?ARCH not set}"

case "$ARCH" in
  x86_64|amd64) ARCH="amd64" ;;
  aarch64|arm64) ARCH="arm64" ;;
  *)
    echo "Unsupported ARCH: $ARCH"
    exit 1
    ;;
esac

echo ">> Using ARCH=$ARCH"

# ==================================================
# Timezone
# ==================================================
cp ${PWD}/scripts/.bashrc ${HOME}/.bashrc
# add sudoers manual
sudo timedatectl set-timezone ${TIMEZONE}
timedatectl

echo "== Kubernetes / K8s Tooling Setup =="

# ==================================================
# Base packages
# ==================================================
sudo apt autoremove --purge -y
sudo apt update -y
sudo apt install -y \
  ca-certificates \
  curl \
  apt-transport-https \
  gnupg \
  wget \
  libnss3-tools \
  apache2-utils \
  yamllint

# ==================================================
# Docker
# ==================================================
echo ">> Installing Docker"

if ! command -v docker >/dev/null 2>&1; then
  sudo apt remove -y docker docker-engine docker.io containerd runc 2>/dev/null || true

  sudo mkdir -p /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/ubuntu/gpg \
    | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg

  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] \
https://download.docker.com/linux/ubuntu \
$(lsb_release -cs) stable" \
    | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null

  sudo apt update -y
  sudo apt install -y \
    docker-ce \
    docker-ce-cli \
    containerd.io \
    docker-buildx-plugin \
    docker-compose-plugin
fi

# curl -SL https://github.com/docker/compose/releases/download/v5.0.2/docker-compose-darwin-aarch64 -o ~/.docker/cli-plugins/docker-compose

# Enable + start Docker
sudo systemctl enable --now docker
# Ensure docker group exists
sudo groupadd docker 2>/dev/null || true

# Add user to docker group (non-breaking)
if ! id -nG "$USER" | grep -qw docker; then
  sudo usermod -aG docker "$USER"
  echo "⚠️  Added $USER to docker group"
  echo "ℹ️  Log out & back in OR run: newgrp docker"
fi

# Safe checks (DO NOT FAIL SCRIPT)
docker --version || true
docker buildx version || true
docker compose version || true

# ==================================================
# kubectl | kubeconform | kustomize
# ==================================================
echo ">> ${WHTE}Installing kubectl...${RES}"

curl -LO https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/${ARCH}/kubectl
sudo install -o root -g root -m 0755 kubectl /usr/local/bin/kubectl
rm kubectl
kubectl version --client

echo ">> ${WHTE}Installing kubeconform...${RES}"

curl -sLO https://github.com/yannh/kubeconform/releases/latest/download/kubeconform-linux-${ARCH}.tar.gz
tar -xzf kubeconform-linux-${ARCH}.tar.gz
rm -rf kubeconform-linux-${ARCH}.tar.gz
sudo chmod +x kubeconform
sudo mv kubeconform /usr/local/bin/
kubeconform --v

echo ">> ${WHTE}Installing kubeconform$...${RES}"

curl -LO https://github.com/kubernetes-sigs/kustomize/releases/download/kustomize/v5.1.1/kustomize_v5.1.1_linux_${ARCH}.tar.gz
tar -xzf kustomize_v5.1.1_linux_${ARCH}.tar.gz
rm -rf kustomize_v5.1.1_linux_${ARCH}.tar.gz
sudo chmod +x kustomize
sudo mv kustomize /usr/local/bin/
kustomize version

# ==================================================
# k3d
# ==================================================
echo ">> ${ORA}Installing K3D${WHTE}...${RES}"

K3D_URL="https://github.com/k3d-io/k3d/releases/latest/download/k3d-linux-${ARCH}"
K3D_MIRROR="https://ghproxy.com/${K3D_URL}"

curl -4 -L --retry 5 --retry-delay 3 \
  --speed-limit 10000 --speed-time 30 \
  -o k3d "$K3D_URL" \
|| curl -4 -L -o k3d "$K3D_MIRROR"

chmod +x k3d
sudo chown root:root k3d
sudo mv k3d /usr/local/bin/k3d
k3d version

# ==================================================
# Helm
# ==================================================
echo ">> ${LYEL}Installing Helm${WHTE}...${RES}"

if ! command -v helm >/dev/null 2>&1; then
  curl -fsSL https://baltocdn.com/helm/signing.asc \
    | sudo gpg --dearmor -o /usr/share/keyrings/helm.gpg

  echo "deb [signed-by=/usr/share/keyrings/helm.gpg] \
https://baltocdn.com/helm/stable/debian/ all main" \
  | sudo tee /etc/apt/sources.list.d/helm.list > /dev/null

  sudo apt update -y
  sudo apt install -y helm
  sudo chown root:root /usr/local/bin/helm
fi

helm version

# ==================================================
# mkcert (APT-FIRST, NO GITHUB)
# ==================================================
echo ">> ${LCYN}Installing MKCert${WHTE}...${RES}"

sudo apt install -y mkcert
mkdir ${PWD}/certs || true
mkcert --version

# ==================================================
# htpasswd
# ==================================================
echo ">> Verifying htpasswd"
which htpasswd

# ==================================================
# MinIO client (mc)
# ==================================================
echo ">> ${LRED}Installing MinIO client (mc)${WHTE}...${RES}"

case "$ARCH" in
  amd64) MC_URL="https://dl.min.io/client/mc/release/linux-amd64/mc" ;;
  arm64) MC_URL="https://dl.min.io/client/mc/release/linux-arm64/mc" ;;
  *)
    echo "Unsupported ARCH for mc: $ARCH"
    exit 1
    ;;
esac

curl -fL --retry 5 --retry-delay 3 \
  --connect-timeout 10 \
  --max-time 300 \
  -o mc "$MC_URL"

# HARD FAIL if not ELF
if ! file mc | grep -q ELF; then
  echo "❌ mc download is NOT a binary. Aborting."
  rm -f mc
  exit 1
fi

chmod +x mc
sudo chown root:root mc
sudo mv mc /usr/local/bin/mc
mkdir -p ${HOME}/.mc/certs/CAs/ || true
mc --version

# ==================================================
# Argo CD binary
# ==================================================
echo ">> ${LMAG}Installing Argo CD binary${WHTE}...${RES}"

curl -sSL -o argocd https://github.com/argoproj/argo-cd/releases/latest/download/argocd-linux-${ARCH}
chmod +x argocd
sudo mv argocd /usr/local/bin/
argocd version

echo "== Setup Complete =="

# # Add cloudflare gpg key
# sudo mkdir -p --mode=0755 /usr/share/keyrings
# curl -fsSL https://pkg.cloudflare.com/cloudflare-public-v2.gpg | sudo tee /usr/share/keyrings/cloudflare-public-v2.gpg >/dev/null

# # Add this repo to your apt repositories
# echo 'deb [signed-by=/usr/share/keyrings/cloudflare-public-v2.gpg] https://pkg.cloudflare.com/cloudflared any main' | sudo tee /etc/apt/sources.list.d/cloudflared.list

# # install cloudflared
# sudo apt-get update && sudo apt-get install cloudflared

# sudo cloudflared service install eyJhIjoiMzQ4NWIyYmI5YzEyN2U2YmU2NDY0N2EwY2RjZWUyOGEiLCJ0IjoiZjg0MjdiZjgtNzY2My00MGQwLTk0YmQtMzMzMGQzOGM1MmIyIiwicyI6Ik56RmpZV1V3TW1FdE16QTFPQzAwWXpNM0xXSXdZV1F0WlRFd05UVXdPREl5WkRrdyJ9

# docker run --privileged --rm tonistiigi/binfmt --install
# docker rmi tonistiigi/binfmt
# docker buildx create \
#   --name multiarch \
#   --driver docker-container \
#   --driver-opt network=host \
#   --use

# sudo apt install -y qemu-user-static
