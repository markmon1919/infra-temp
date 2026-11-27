# ============================================================
# 🌍 Global Settings
# ============================================================
global:
  environment: ${ENVIRONMENT}
  domain_name: ${DOMAIN_NAME}
  domain: ${DOMAIN}
  use_nipio: true
  host_ip: ${HOST_IP}
  host_gateway_ip: ${HOST_GATEWAY_IP}
  auth:
    registry_enabled: ${CONTAINER_REGISTRY_AUTH}
    registry_secret: ${CONTAINER_REGISTRY_SECRET}
    registry_username: ${CONTAINER_REGISTRY_USERNAME}
    registry_password: ${CONTAINER_REGISTRY_PASSWORD}
    registry_server: localhost:${CONTAINER_REGISTRY_LOCAL_PORT}
  backup:
    s3_enabled: false
    s3_bucket: ${AWS_BUCKET}
    s3_daily_hr: 12 # every 12:00pm
    db_enabled: false
    db_every_min: 60 # every hour

# ============================================================
# 🔐 Secrets
# ============================================================
secret:
  env: {}
  tls:
    enabled: true
    name: ${DOMAIN_NAME}-tls
    cert: ${CERTS_ABS_PATH}/${DOMAIN_NAME}-cert.pem
    key:  ${CERTS_ABS_PATH}/${DOMAIN_NAME}-key.pem

# ============================================================
# 📜 MKCert CA Server
# ============================================================
ca_server:
  image:
    repository: localhost:${CONTAINER_REGISTRY_LOCAL_PORT}/ca-server
    tag: ${TAG}-${ARCH}
    pull_policy: Always
  container_name: ca-server
  port: ${CA_SERVER_PORT}
  replica_count: 1
  volumes:
    name: ca-server-data
    mode: ReadWriteOnce
    storage: ${CA_SERVER_STORAGE}
    path: ${CA_SERVER_PVC}

# ============================================================
# 🧩 Container Registry Page
# ============================================================
registry:
  image:
    repository: localhost:${CONTAINER_REGISTRY_LOCAL_PORT}/registry
    tag: ${TAG}-${ARCH}
    pull_policy: Always
  container_name: registry
  port: ${REGISTRY_PORT}
  replica_count: ${REGISTRY_REPLICAS}

# ============================================================
# 📈 Prometheus
# ============================================================
prometheus:
  image:
    repository: localhost:${CONTAINER_REGISTRY_LOCAL_PORT}/prometheus
    tag: ${TAG}-${ARCH}
    pull_policy: Always
  container_name: prometheus
  port: ${PROMETHEUS_PORT}
  replica_count: 1
  # volumes:
  #   name: grafana-data
  #   type: PersistentVolumeClaim
  #   mode: [ "ReadWriteOnce" ]
  #   storage: ${GRAFANA_STORAGE}
  #   path: ${PROMETHEUS_EPH}

# ============================================================
# 🌀 Grafana
# ============================================================
grafana:
  image:
    repository: localhost:${CONTAINER_REGISTRY_LOCAL_PORT}/grafana
    tag: ${TAG}-${ARCH}
    pull_policy: Always
  container_name: grafana
  port: ${GRAFANA_PORT}
  replica_count: ${GRAFANA_REPLICAS}
  volumes:
    name: grafana-data
    mode: ReadWriteOnce
    storage: ${GRAFANA_STORAGE}
    path: ${GRAFANA_PVC}
  
# ============================================================
# 🐮 Rancher
# ============================================================
rancher:
  image:
    repository: localhost:${CONTAINER_REGISTRY_LOCAL_PORT}/rancher
    tag: ${TAG}-${ARCH}
    pull_policy: Always
  container_name: rancher
  replica_count: ${RANCHER_REPLICAS}

# ============================================================
# 🪣 Minio S3 Bucket
# ============================================================
minio:
  image:
    repository: localhost:${CONTAINER_REGISTRY_LOCAL_PORT}/minio
    tag: ${TAG}-${ARCH}
    pull_policy: Always
  container_name: minio
  replica_count: ${S3_REPLICAS}

# ============================================================
# 🐙 Argo CD
# ============================================================
argo_cd:
  image:
    repository: localhost:${CONTAINER_REGISTRY_LOCAL_PORT}/argo-cd
    tag: ${TAG}-${ARCH}
    pull_policy: Always
  container_name: argo-cd

# ============================================================
# 🔍 ElasticSearch
# ============================================================
elasticsearch:
  image:
    repository: localhost:${CONTAINER_REGISTRY_LOCAL_PORT}/elasticsearch
    tag: ${TAG}-${ARCH}
    pull_policy: Always
  container_name: elasticsearch
  port: ${ELASTICSEARCH_PORT}

# ============================================================
# 🕊️ Fluent-Bit
# ============================================================
fluent_bit:
  image:
    repository: localhost:${CONTAINER_REGISTRY_LOCAL_PORT}/fluent-bit
    tag: ${TAG}-${ARCH}
    pull_policy: Always
  container_name: fluent-bit
  port: ${FLUENTBIT_PORT}
  volumes:
    mode: FileOrCreate
    path: /fluent-bit/etc/conf

# ============================================================
# 📊 Kibana
# ============================================================
kibana:
  image:
    repository: localhost:${CONTAINER_REGISTRY_LOCAL_PORT}/kibana
    tag: ${TAG}-${ARCH}
    pull_policy: Always
  container_name: kibana
  port: ${KIBANA_PORT}