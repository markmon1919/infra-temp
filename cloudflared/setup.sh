#!/usr/bin/env bash

set -euo pipefail


# ======================================================
# 2️⃣ Derived variables
# ======================================================
TUNNEL_NAME="${DOMAIN}"
CFG_DIR="/etc/cloudflared"
CFG_FILE="${CFG_DIR}/config.yml"
SVC_FILE="/etc/systemd/system/cloudflared.service"
TUNNEL_ORIGIN_CERT="${CFG_DIR}/cert.pem"

export TUNNEL_NAME CFG_FILE CFG_DIR TUNNEL_ORIGIN_CERT

VARS_TO_SUBST="\${DOMAIN} \${OMADA_MGMT_PORT} \${OMADA_CAPTIVE_PORT} \${CLOUDFLARED_SSH_PORT} \${TUNNEL_NAME} \${CFG_FILE} \${CFG_DIR} \${TUNNEL_ORIGIN_CERT}"

echo ""
echo "🚀 Installing Cloudflared Tunnel: ${TUNNEL_NAME}"
echo "=============================================="

# ======================================================
# 3️⃣ Install dependencies
# ======================================================
echo "📦 Installing dependencies..."
sudo apt update -y
sudo apt install -y curl jq lsb-release

# ======================================================
# 4️⃣ Install cloudflared
# ======================================================
if ! command -v cloudflared > /dev/null; then
  echo "⬇️ Installing latest Cloudflared..."
  sudo curl -fsSL \
    https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64 \
    -o /usr/local/bin/cloudflared

  sudo chmod +x /usr/local/bin/cloudflared
else
  echo "✅ Cloudflared installed: $(cloudflared --version)"
fi

# ======================================================
# 5️⃣ Create system user for cloudflared
# ======================================================
if ! id "${CLOUDFLARED_USER}" >/dev/null 2>&1; then
  echo "👤 Creating restricted user: ${CLOUDFLARED_USER}"
  sudo useradd -r -s /usr/sbin/nologin ${CLOUDFLARED_USER}
fi

sudo mkdir -p /home/${CLOUDFLARED_USER}/.${CLOUDFLARED_USER}
sudo chown -R ${CLOUDFLARED_USER}:${CLOUDFLARED_USER} /home/${CLOUDFLARED_USER}
sudo chmod 700 /home/${CLOUDFLARED_USER}

# ======================================================
# 6️⃣ Authenticate with Cloudflare (if needed)
# ======================================================
if [[ ! -f "${CFG_DIR}/cert.pem" ]]; then
  echo "🌐 Cloudflare login required..."
  cloudflared tunnel login

  sudo mkdir -p "$CFG_DIR"
  sudo cp ~/.cloudflared/cert.pem "$CFG_DIR/cert.pem"
  sudo chown ${CLOUDFLARED_USER}:${CLOUDFLARED_USER} "$CFG_DIR/cert.pem"
else
  echo "✅ Already authenticated"
fi

# ======================================================
# 7️⃣ Create or reuse tunnel
# ======================================================
if ! cloudflared tunnel list | grep -q "$TUNNEL_NAME"; then
  echo "🆕 Creating tunnel: ${TUNNEL_NAME}"
  cloudflared tunnel create "${TUNNEL_NAME}"
fi

UUID=$(cloudflared tunnel list | grep "$TUNNEL_NAME" | awk '{print $1}')
export UUID

echo "🔑 Tunnel UUID: ${UUID}"

# Copy credential file
sudo cp ~/.cloudflared/${UUID}.json "$CFG_DIR/${UUID}.json" || true
sudo chown ${CLOUDFLARED_USER}:${CLOUDFLARED_USER} "$CFG_DIR/${UUID}.json"
sudo chmod 600 "$CFG_DIR/${UUID}.json"

# ======================================================
# 8️⃣ Generate config.yml
# ======================================================
echo ""
echo "📝 Writing config: ${CFG_FILE}"

envsubst "${VARS_TO_SUBST} \${UUID}" < ./cloudflared/config.tpl > ${CFG_FILE}
sudo chown ${CLOUDFLARED_USER}:${CLOUDFLARED_USER} ${CFG_FILE}
sudo chmod 600 ${CFG_FILE}

# # ======================================================
# 9️⃣ Generate systemd service
# ======================================================
echo ""
echo "⚙️ Writing system service: ${SVC_FILE}"
envsubst "${VARS_TO_SUBST} \${CLOUDFLARED_USER}" < ./cloudflared/service.tpl > ${SVC_FILE}
sudo chmod 644 ${SVC_FILE}

# ======================================================
# 🔟 Enable system service
# ======================================================
sudo systemctl daemon-reload
sudo systemctl enable cloudflared
sudo systemctl restart cloudflared

# ======================================================
# 11️⃣ Validate tunnel
# ======================================================
echo ""
echo "✅ Cloudflared service status:"
sudo systemctl --no-pager --lines=20 status cloudflared || true

echo ""
echo "🔍 Tunnel info:"
cloudflared tunnel info "${TUNNEL_NAME}"

echo ""
echo "🎉 DONE! Tunnel Active:"
echo "    Omada:  https://omada.${DOMAIN}"
echo "    SSH:    ssh remote.${DOMAIN}"
echo "    Wildcard:  *.${DOMAIN}"
