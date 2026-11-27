tunnel: "${TUNNEL_NAME}"
credentials-file: "${CFG_DIR}/${UUID}.json"
origincert: "${CFG_DIR}/cert.pem"

no-autoupdate: true
protocol: http2
prefer-ipv6: false

ingress:
  # 1️⃣ Omada Management Portal
  - hostname: "omada.${DOMAIN}"
    service: "https://127.0.0.1:${OMADA_MGMT_PORT}"
    originRequest:
      noTLSVerify: true

  # 2️⃣ Omada Captive Portal
  - hostname: "omada-portal.${DOMAIN}"
    service: "https://127.0.0.1:${OMADA_CAPTIVE_PORT}"
    originRequest:
      noTLSVerify: true

  # 3️⃣ Remote SSH access
  - hostname: "remote.${DOMAIN}"
    service: "ssh://127.0.0.1:${CLOUDFLARED_SSH_PORT}"

  # 4️⃣ Wildcard catch-all
  - hostname: "*.${DOMAIN}"
    service: "https://127.0.0.1:443"
    originRequest:
      noTLSVerify: true

  # 5️⃣ Fallback
  - service: "http_status:404"
    status: 404

# 5️⃣ Local DNS-over-HTTPS proxy
proxy-dns: false
proxy-dns-address: 127.0.0.1
proxy-dns-port: 5053
proxy-dns-upstream:
  - "https://1.1.1.1/dns-query"
  - "https://1.0.0.1/dns-query"
  