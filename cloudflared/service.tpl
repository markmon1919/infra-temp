[Unit]
Description=Cloudflared Tunnel (${TUNNEL_NAME})
After=network-online.target
Wants=network-online.target
StartLimitIntervalSec=0

[Service]
Type=simple

User=${CLOUDFLARED_USER}
Group=${CLOUDFLARED_USER}
Environment=HOME=/home/${CLOUDFLARED_USER}
Environment=TUNNEL_ORIGIN_CERT=/etc/cloudflared/cert.pem

ExecStart=/usr/local/bin/${CLOUDFLARED_USER} \
  --config ${CFG_FILE} \
  --no-autoupdate \
  tunnel run

Restart=always
RestartSec=3

AmbientCapabilities=CAP_NET_BIND_SERVICE
NoNewPrivileges=true
ProtectSystem=full
ProtectHome=true
PrivateTmp=true
ProtectDevices=true
ProtectKernelTunables=true
ProtectKernelModules=true
ProtectControlGroups=true

[Install]
WantedBy=multi-user.target
