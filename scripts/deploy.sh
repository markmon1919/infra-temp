#!/usr/bin/env bash

set -euo pipefail


# ======================================================
# 🧱 Ensure container-registry is running before cluster
# ======================================================
if ! docker ps --format '{{.Names}}' | grep -q "$CONTAINER_REGISTRY_NAME"; then
    echo -e "\\n🧱 Starting local Docker Container Registry..."
    docker compose --profile container-registry up -d

    echo "⏳ Waiting for registry to respond..."
    until curl -u "${CONTAINER_REGISTRY_USERNAME}:${CONTAINER_REGISTRY_PASSWORD}" \
        -fsSL "http://localhost:${CONTAINER_REGISTRY_LOCAL_PORT}/v2/_catalog" >/dev/null 2>&1; do
        sleep 1
    done

    echo -e "✅ Registry is ready.\\n"
else
    echo -e "✅ Container Registry already running.\\n"
fi

# =============================================================
# 🔗 Connect container-registry, mysql and omada to k3d network
# =============================================================
NETWORK="k3d-${CLUSTER_NAME}"
# 1. Make sure network exists
if ! docker network ls --format '{{.Name}}' | grep -qx "$NETWORK"; then
    echo "❌ Docker network '${NETWORK}' not found."
    exit 1
fi
# 2. Try to connect and capture both stdout + stderr (container-registry)
registry_out="$(docker network connect "${NETWORK}" "${CONTAINER_REGISTRY_NAME}" 2>&1)" || true
exit_code=$?
# 3. Decide what happened
if [[ "$registry_out" == *"already exists"* ]]; then
    echo -e "🐳  ${LCYN}Registry${RES} already connected to docker network ${BLU}${NETWORK}${RES}."
elif [[ $exit_code -eq 0 ]]; then
    echo -e "🐳  ${LCYN}Registry${RES} connected to docker network ${BLU}${NETWORK}${RES}."
else
    echo -e "❌ Failed to connect ${LCYN}Registry${RES} to docker network ${BLU}${NETWORK}${RES}."
    echo "---- docker output ----"
    echo "$registry_out"
    echo "------------------------"
    exit "$exit_code"
fi
# 4. Try to connect and capture both stdout + stderr (mysql)
mysql_out="$(docker network connect "${NETWORK}" mysql 2>&1)" || true
exit_code=$?
# 5. Decide what happened
if [[ "$mysql_out" == *"already exists"* ]]; then
    echo -e "🐬  ${RED}MySQL${RES} already connected to docker network ${BLU}${NETWORK}${RES}."
elif [[ $exit_code -eq 0 ]]; then
    echo -e "🐬  ${RED}MySQL${RES} connected to docker network ${BLU}${NETWORK}${RES}."
else
    echo -e "❌ Failed to connect ${RED}MySQL${RES} to docker network ${BLU}${NETWORK}${RES}."
    echo "---- docker output ----"
    echo "$mysql_out"
    echo "------------------------"
    exit "$exit_code"
fi
# 6. Try to connect and capture both stdout + stderr (omada)
omada_out="$(docker network connect "${NETWORK}" omada 2>&1)" || true
exit_code=$?
# 7. Decide what happened
if [[ "$omada_out" == *"already exists"* ]]; then
    echo -e "🛜  ${LYEL}Omada${RES} already connected to docker network ${BLU}${NETWORK}${RES}."
elif [[ $exit_code -eq 0 ]]; then
    echo -e "🛜  ${LYEL}Omada${RES} connected to docker network ${BLU}${NETWORK}${RES}."
else
    echo -e "❌ Failed to connect ${LYEL}Omada${RES} to docker network ${BLU}${NETWORK}${RES}."
    echo "---- docker output ----"
    echo "$omada_out"
    echo "------------------------"
    exit "$exit_code"
fi

# ========================================
# Wait for Kubernetes nodes to be ready
# ========================================
echo -e "\\n⏳ Checking Kubernetes nodes..."
if ! kubectl get nodes --no-headers | grep -q "Ready"; then
  echo "⏳ Waiting for nodes to become Ready..."
  sleep 10
  kubectl wait --for=condition=Ready nodes --all --timeout=120s
else
  echo "✅ Nodes are ready."
fi

# --- # MOVE SOON IF BUILD CI_CID
# =====================================================================
# Generate Chart.yaml | values.yaml | values-env.yaml from template
# =====================================================================
CHART=${PWD}/charts
CERTS_ABS_PATH=$(dirname ${PWD})/picto-infra/certs
export CHART CERTS_ABS_PATH

generate_envsubst_vars() {
  grep -E '^[A-Za-z_][A-Za-z0-9_]*=' "$1" \
    | cut -d '=' -f1 \
    | awk '{printf "${%s} ", $1}' \
    | sed 's/ $//'  # remove trailing space
}

VARS_TO_SUBST="$(generate_envsubst_vars "$ENV_FILE")"
VARS_TO_SUBST="${VARS_TO_SUBST} \${CERTS_ABS_PATH} \${TAG} \${ARCH} \${HOST_IP} \${HOST_GATEWAY_IP} \${GIT_REPO}"

envsubst "${VARS_TO_SUBST}" < "${CHART}/Chart.tpl"   > "${CHART}/Chart.yaml"
envsubst "${VARS_TO_SUBST}" < "${CHART}/values.tpl" > "${CHART}/values.yaml"

echo "secret:" > "${CHART}/values-secret.yaml"
echo "  env:" >> "${CHART}/values-secret.yaml"

while IFS='=' read -r key _ || [[ -n "$key" ]]; do
  [[ "$key" =~ ^# ]] && continue   # skip comments
  [[ -z "$key" ]] && continue      # skip blanks

  key="$(echo "$key" | xargs)"     # trim spaces
  
  echo "    ${key}: \"$(echo -n "${!key}" | xargs)\"" \
    >> "${CHART}/values-secret.yaml"
done < "$ENV_FILE"

# ======================================================
#   🚀 Helm Upgrade / Install
# ======================================================
# Update Helm Repository
echo -e "\\n⛵ ${WHTE}Installing Helm Repos...${RES}"
helm repo add rancher-latest https://releases.rancher.com/server-charts/latest
# helm repo add minio https://operator.min.io
helm repo add minio https://charts.min.io/
helm repo add argo https://argoproj.github.io/argo-helm
helm repo add elastic https://helm.elastic.co
helm repo add fluent https://fluent.github.io/helm-charts
helm repo update

# Install Rancher
echo -e "\\n🐮 ${WHTE}Installing ${LCYN}Rancher${WHTE}...${RES}"
echo -e "\\n📦 ${WHTE}Ensuring namespace${RES}: ${CYN}cattle-system ${WHTE}exists...${RES}"
kubectl apply -f - <<EOF >/dev/null
apiVersion: v1
kind: Namespace
metadata:
  name: cattle-system
EOF
echo -e "✅ Namespace: ${CYN}cattle-system${RES} ready${WHTE}.${RES}"

echo -e "\\n🔐 ${WHTE}Creating secret${RES}: ${YEL}${CONTAINER_REGISTRY_SECRET}${WHTE}...${RES}"
kubectl create secret docker-registry ${CONTAINER_REGISTRY_SECRET} \
  -n cattle-system \
  --docker-server="localhost:${CONTAINER_REGISTRY_LOCAL_PORT}" \
  --docker-username="${CONTAINER_REGISTRY_USERNAME}" \
  --docker-password="${CONTAINER_REGISTRY_PASSWORD}" \
  --dry-run=client -o yaml | kubectl apply -f -

helm upgrade --install rancher rancher-latest/rancher \
  -n cattle-system --create-namespace \
  --set replicas=${RANCHER_REPLICAS} \
  --set bootstrapPassword=${RANCHER_PASSWORD} \
  --set ingress.enabled=false \
  --set rancherWebhook.enabled=true \
  --set privateCA=false \
  --set tls=external \
  --set-file secret.tls.cert=${CERTS_ABS_PATH}/${DOMAIN_NAME}-cert.pem \
  --set-file secret.tls.key=${CERTS_ABS_PATH}/${DOMAIN_NAME}-key.pem \
  \
  --set privateRegistry.enabled=true \
  --set privateRegistry.registryUrl=localhost:${CONTAINER_REGISTRY_LOCAL_PORT} \
  --set privateRegistry.user=${CONTAINER_REGISTRY_USERNAME} \
  --set privateRegistry.password=${CONTAINER_REGISTRY_PASSWORD} \
  --set privateRegistry.isDefault=true \
  \
  --set imagePullSecrets[0].name=${CONTAINER_REGISTRY_SECRET} \
  --set image.repository=localhost:${CONTAINER_REGISTRY_LOCAL_PORT}/rancher \
  --set image.tag=${TAG}-${ARCH}

echo -e "\\n⏳ ${WHTE}Waiting for Rancher deployment to be ready...${RES}"
kubectl -n cattle-system rollout status deploy/rancher --timeout=300s
# disable first-login bootstrap admin
kubectl -n cattle-system patch setting first-login \
  --type merge -p '{"value":"false"}' >/dev/null 2>&1 || true

echo -e "🐮 ${LCYN}Rancher${RES} is ready${WHTE}.${RES}"

echo -e "\\n⏳ ${WHTE}Waiting for Traefik CRDs to be ready...${RES}"

# kubectl apply -f https://raw.githubusercontent.com/traefik/traefik/v2.15/docs/content/reference/dynamic-configuration/kubernetes-crd-definition-v1.yml

TRAEFIK_CRDS=("ingressroutes.traefik.io" "middlewares.traefik.io" "tlsoptions.traefik.io")

for crd in "${TRAEFIK_CRDS[@]}"; do
    echo -n "🔍 ${crd}... "
    if kubectl get crd "${crd}" >/dev/null 2>&1; then
        version=$(kubectl get crd "${crd}" -o jsonpath='{.spec.versions[0].name}')
        if [[ "$version" == "v1alpha1" ]]; then
            echo "✅ exists with version ${version}"
        else
            echo "⚠ exists but version is ${version} (expected v1alpha1)"
        fi
    else
        echo "⏳ waiting for CRD..."
        until kubectl get crd "${crd}" >/dev/null 2>&1; do
            sleep 1
        done
        echo -e "✅ Traefik CRDs ready${WHTE}.${RES}\\n"
    fi
done

echo -e "\n✅ All Traefik CRDs are ready${WHTE}.${RES}\n"

# NOTE: make sure registry-auth secret is created in picto-infra namespace
echo -e "\\n📦 ${WHTE}Ensuring namespace${RES}: ${CYN}${GIT_REPO} ${WHTE}exists...${RES}"
kubectl apply -f - <<EOF >/dev/null
apiVersion: v1
kind: Namespace
metadata:
  name: ${GIT_REPO}
EOF
echo -e "✅ Namespace: ${CYN}${GIT_REPO}${RES} ready${WHTE}.${RES}"

echo -e "\\n🔐 ${WHTE}Creating secret${RES}: ${YEL}${CONTAINER_REGISTRY_SECRET}${WHTE}...${RES}"
kubectl create secret docker-registry ${CONTAINER_REGISTRY_SECRET} \
  -n ${GIT_REPO} \
  --docker-server="localhost:${CONTAINER_REGISTRY_LOCAL_PORT}" \
  --docker-username="${CONTAINER_REGISTRY_USERNAME}" \
  --docker-password="${CONTAINER_REGISTRY_PASSWORD}" \
  --dry-run=client -o yaml | kubectl apply -f -

# Install MinIO S3 Bucket
echo -e "\\n🪣 ${WHTE}Installing ${LRED}MinIO S3 Bucket${WHTE}...${RES}"
# helm upgrade --install minio minio/operator \
helm upgrade --install minio minio/minio \
  -n ${GIT_REPO} --create-namespace \
  --set rootUser=${AWS_ACCESS_KEY_ID} \
  --set rootPassword=${AWS_SECRET_ACCESS_KEY} \
  --set replicas=${S3_REPLICAS} \
  --set persistence.enabled=true \
  --set persistence.size=100Gi \
  --set persistence.storageClass=local-path \
  \
  --set resources.requests.memory=1Gi \
  --set resources.requests.cpu=100m \
  --set resources.limits.memory=20Gi \
  --set resources.limits.cpu=1 \
  \
  --set mode=distributed \
  --set service.type=ClusterIP \
  --set ingress.enabled=false \
  --set console.enabled=true \
  --set console.service.type=ClusterIP \
  --set prometheus.enabled=true \
  --set prometheus.servicemonitor.enabled=true \
  --set postJob.enabled=false \
  --set defaultBucket.enabled=true \
  --set defaultBucket.name=${AWS_BUCKET} \
  --set defaultBucket.policy=none \
  \
  --set imagePullSecrets[0].name=${CONTAINER_REGISTRY_SECRET} \
  --set image.repository=localhost:${CONTAINER_REGISTRY_LOCAL_PORT}/minio \
  --set image.tag=${TAG}-${ARCH}

# Install Argo CD
echo -e "\\n🐙 ${WHTE}Installing ${MAG}Argo CD${WHTE}...${RES}"
helm upgrade --install argocd argo/argo-cd \
  -n ${GIT_REPO} --create-namespace \
  --set configs.secret.argocdServerAdminPassword=${ARGOCD_SECRET} \
  --set server.extraArgs[0]=--insecure \
  \
  --set global.domain=argo-cd.${DOMAIN} \
  --set global.imagePullSecrets[0].name=${CONTAINER_REGISTRY_SECRET} \
  --set global.image.repository=localhost:${CONTAINER_REGISTRY_LOCAL_PORT}/argo-cd \
  --set global.image.tag=${TAG}-${ARCH}

# Install ElasticSearch
echo -e "\\n🔍 ${WHTE}Installing ${ORA}ElasticSearch${WHTE}...${RES}"
helm upgrade --install elasticsearch elastic/elasticsearch \
  -n ${GIT_REPO} --create-namespace \
  --set replicas=1 \
  --set minimumMasterNodes=1 \
  --set httpPort=${ELASTICSEARCH_PORT} \
  --set ingress.enabled=false \
  --set esJavaOpts="${ES_JAVA_OPTS}" \
  \
  --set resources.requests.cpu=500m \
  --set resources.requests.memory=1Gi \
  --set resources.limits.memory=2Gi \
  --set volumeClaimTemplate.resources.requests.storage=20Gi \
  \
  --set imagePullSecrets[0].name=${CONTAINER_REGISTRY_SECRET} \
  --set image=localhost:${CONTAINER_REGISTRY_LOCAL_PORT}/elasticsearch \
  --set imageTag=${TAG}-${ARCH}

# Install FluentBit
echo -e "\\n🕊️  ${WHTE}Installing ${BLU}FluentBit${WHTE}...${RES}"
helm upgrade --install fluent-bit fluent/fluent-bit \
  -n ${GIT_REPO} --create-namespace \
  --set replicaCount=1 \
  --set service.type=ClusterIP \
  --set service.port=${FLUENTBIT_PORT} \
  --set ingress.enabled=false \
  \
  --set imagePullSecrets[0].name=${CONTAINER_REGISTRY_SECRET} \
  --set image.repository=localhost:${CONTAINER_REGISTRY_LOCAL_PORT}/fluent-bit \
  --set image.tag=${TAG}-${ARCH}
  # --set backend.type=es \
  # --set backend.es.host=elasticsearch-master \
  # --set backend.es.port=${ELASTICSEARCH_PORT} \
  # --set backend.es.logstash_prefix=kubernetes \
  # --set backend.es.replace_dots=true

# Install Kibana
echo -e "\\n📊 ${WHTE}Installing ${LMAG}Kibana${WHTE}...${RES}"
helm upgrade --install kibana elastic/kibana \
  -n ${GIT_REPO} --create-namespace \
  --set replicas=1 \
  --set elasticsearch.hosts=http://elasticsearch-master:${ELASTICSEARCH_PORT} \
  --set service.type=ClusterIP \
  --set service.port=${KIBANA_PORT} \
  --set ingress.enabled=false \
  --no-hooks \
  --timeout 10m \
  \
  --set imagePullSecrets[0].name=${CONTAINER_REGISTRY_SECRET} \
  --set image=localhost:${CONTAINER_REGISTRY_LOCAL_PORT}/kibana \
  --set imageTag=${TAG}-${ARCH}

# Deploy Helm Release
echo -e "\\n🚀 ${WHTE}Deploying Helm Release ${LYEL}${GIT_REPO}${WHTE}...${RES}"
kubectl -n ${GIT_REPO} delete secret ${CONTAINER_REGISTRY_SECRET} --ignore-not-found
helm upgrade --install ${GIT_REPO} ${CHART} \
  -n ${GIT_REPO} --create-namespace \
  -f ${CHART}/values.yaml \
  -f ${CHART}/values-secret.yaml \
  --set-file secret.tls.cert=${CERTS_ABS_PATH}/${DOMAIN_NAME}-cert.pem \
  --set-file secret.tls.key=${CERTS_ABS_PATH}/${DOMAIN_NAME}-key.pem \
  \
  --set registry.image.repository=localhost:${CONTAINER_REGISTRY_LOCAL_PORT}/registry \
  --set registry.image.tag=${TAG}-${ARCH} \
  --set prometheus.image.repository=localhost:${CONTAINER_REGISTRY_LOCAL_PORT}/prometheus \
  --set prometheus.image.tag=${TAG}-${ARCH} \
  --set grafana.image.repository=localhost:${CONTAINER_REGISTRY_LOCAL_PORT}/grafana \
  --set grafana.image.tag=${TAG}-${ARCH}

# ======================================================
#   🔍 Post-deploy checks
# ======================================================
echo -e "\\n📋 Deployed pods:"
kubectl get pods -n ${GIT_REPO}

echo -e "\\n🏁 ${CYN}Kubernetes build completed ${RES}! 🏁"

# ======================================================
#   📜 Serve mkcert Root CA
# ======================================================
# echo -e "\n🔐 Preparing mkcert root CA for local network devices..."
# # Find mkcert root CA path
# local CAROOT
# CAROOT=$(mkcert -CAROOT 2> /dev/null)
# local CA_FILE="${CAROOT}/rootCA.pem"

# if [[ ! -f "$CA_FILE" ]]; then
#   echo "❌ mkcert root CA not found. Run 'mkcert -install' first."
#   exit 1
# fi
# # Copy CA file to current directory
# cp "$CA_FILE" ./mkcert-rootCA.pem

# echo ""
# echo -e "🌐 Serving mkcert CA on:  ${CYN}http://${HOST_IP}:8080/mkcert-rootCA.pem${RES}"
# echo -e "📱 Scan the QR code below or open in mobile browser to trust this CA:\n"
# # Generate and display QR code
# qrencode -t ANSIUTF8 "http://${HOST_IP}:8080/mkcert-rootCA.pem"
# # Serve via Python HTTP server in background
# nohup python3 -m http.server 8080 > /dev/null 2>&1 &
# echo -e "\n✅ mkcert CA is now being served in the background (PID: $!)"
