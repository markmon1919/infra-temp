#!/usr/bin/env bash

set -euo pipefail


REGISTRY_URL="http://localhost:${CONTAINER_REGISTRY_LOCAL_PORT}"

echo -e "\n${MAG}${BOLD}📦 Local Container Registry Overview${RES}"
echo -e "${CYN}───────────────────────────────────────────────────────────────────────────────${RES}"
echo -e "📍 URL:          ${YEL}${REGISTRY_URL}${RES}"
echo -e "🧱 Registry:     ${YEL}${CONTAINER_REGISTRY_NAME}${RES}"
echo -e "🏗️  Host Arch:    ${arch_color} | ${LRED}${HOSTNAME}${RES}"
echo -e "${CYN}───────────────────────────────────────────────────────────────────────────────${RES}\n"

# ===================================================================
#   🧩 Fetch Repositories
# ===================================================================
repos=$(curl -u "${CONTAINER_REGISTRY_USERNAME}:${CONTAINER_REGISTRY_PASSWORD}" \
  -fsSL "${REGISTRY_URL}/v2/_catalog" | jq -r '.repositories[]?' || true)

if [[ -z "${repos}" ]]; then
  echo -e "${YEL}⚠️  No repositories found in ${REGISTRY_URL}.${RES}\n"
  exit 0
fi

# ===================================================================
#   🧠 Combined Table: Repo Name | Tag | Reposutory | Platform
# ===================================================================
printf "${CYN}%-30s %-15s %-55s %-10s${RES}\n" "REPO NAME" "TAG" "REPOSITORY" "PLATFORM"
printf "${CYN}%-30s %-15s %-55s %-10s${RES}\n" "------------------------------" "---------------" "-------------------------------------------------------" "----------"

for repo_name in ${repos}; do
  tags=$(curl -u "${CONTAINER_REGISTRY_USERNAME}:${CONTAINER_REGISTRY_PASSWORD}" \
    -fsSL "${REGISTRY_URL}/v2/${repo_name}/tags/list" | jq -r '.tags[]?' | tr '\n' ' ')
  
  if [[ -z "$tags" ]]; then
    printf "%-30s %-15s %-55s %-10s\n" "${repo_name}" "${RED}<none>${RES}" "${RED}N/A${RES}" "${RED}N/A${RES}"
    continue
  fi

  for tag in ${tags}; do
    platform=$(curl -u "${CONTAINER_REGISTRY_USERNAME}:${CONTAINER_REGISTRY_PASSWORD}" \
      -fsSL "${REGISTRY_URL}/v2/${repo_name}/manifests/${tag}" | \
        jq -r '
          (.manifests // [])
          | map(select(.platform.architecture != "unknown"))
          | .[]?.platform
        ' 2>/dev/null || true)

    if [[ -z "$platform" ]]; then
        arch="unknown"
        os="unknown"
    else
        arch=$(echo "${platform}" | jq -r '.architecture // "unknown"')
        os=$(echo  "${platform}" | jq -r '.os // "unknown"')
    fi

    os_color="${LCYN}${os}${RES}"
    
    
    case "$arch" in
      arm64|aarch64) img_arch_color="${ORA}${arch}${RES}" ;;
      amd64) img_arch_color="${MAG}${arch}${RES}" ;;
      unknown) img_arch_color="${RED}${arch}${RES}" ;;
      *) img_arch_color="${RED}${arch}${RES}" ;;
    esac

    if [ "${ARCH}" == "${arch}" ]; then
        highlight="${BOLD}${LRED}"
    else
        highlight=""
    fi

    echo -e "$(printf "${highlight}%-30s %-15s %-55s %-10s" "${repo_name}" "${tag}" "${repo_name}" "${os_color}/${img_arch_color}")"
  done
done

printf "${CYN}%-30s %-15s %-55s %-10s${RES}\n" "------------------------------" "---------------" "-------------------------------------------------------" "----------"

echo -e "\n${GRE}✅ Registry inspection and architecture verification complete.${RES}\n"
