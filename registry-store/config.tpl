version: 0.1
log:
  level: info
  formatter: text
  fields:
    service: ${CONTAINER_REGISTRY_NAME}
storage:
  filesystem:
    rootdirectory: ${CONTAINER_REGISTRY_PVC}
  delete:
    enabled: ${CONTAINER_REGISTRY_DELETE_ENABLED}
http:
  addr: :${CONTAINER_REGISTRY_PORT}
  headers:
    X-Content-Type-Options: [nosniff]
  # Optional CORS support for dev
    Access-Control-Allow-Origin: ['*']
    Access-Control-Allow-Methods: ['GET', 'OPTIONS', 'DELETE']
    Access-Control-Allow-Headers: ['Authorization', 'Accept', 'Cache-Control', 'Range']
  # draintimeout: 5s
  # nettimeout: 5s
  # readtimeout: 5s
  # writetimeout: 5s
auth:
  htpasswd:
    realm: basic-realm
    path: /auth/htpasswd
health:
  storagedriver:
    enabled: true
    interval: 10s
    threshold: 3
telemetry:
  metrics:
    enabled: true
    endpoint: :${PROMETHEUS_PORT}
  otel:
    enabled: true
    endpoint: "http://0.0.0.0:4318"   # <— dummy, safe, quiet
    service_name: ${CONTAINER_REGISTRY_NAME}
