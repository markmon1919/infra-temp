#!/usr/bin/env bash


echo -e "\\n+-------------------------------------------------+"
echo -e "🚨 ${RED}DANGER:${RES} This will nuke entire infrastructure 🔥"
echo -e "+-------------------------------------------------+\\n"

echo -e "Are you sure ? Type ${BOLD}${LYEL}${GIT_REPO}${RES} to confirm"
read -p "   >> " answer
if [[ "$answer" == "$GIT_REPO" ]]; then
  echo -e "\\n✅ ${LRED}Destroy confirmed ❗${RES}\\n"
else
  echo -e "\\n❌ Aborting..\\n"
  exit 0
fi

# 🧰 1. Stop *all* containers
docker stop $(docker ps -aq) 2> /dev/null || true && \
# 🧰 2. Remove *all* containers (including tagged ones)
docker rm -f $(docker ps -aq) 2> /dev/null || true && \
# 🧰 3. Remove *all* images (including tagged ones)
docker rmi -f $(docker images -aq) 2> /dev/null || true && \
# 🧼 4. Remove unused volumes (old intermediate layers)
docker volume prune -f && \
# 🧱 5. Remove all unused networks (old intermediate layers)
docker network prune -f && \
# 🧱 6. Remove all unused build cache (old intermediate layers)
docker builder prune -af && \
docker buildx rm singlearch && \
docker buildx rm multiarch && \
docker image prun -f && \
# 🧺 7. Remove all volumes (careful: deletes ALL Docker volumes)
docker system prune -af --volumes
# 🧩 8. Delete all namespaces
helm list --all-namespaces -q | xargs -I {} sh -c 'helm uninstall {} -n $(helm list -A | grep {} | awk "{print \$2}") && echo "Removed {}"'
# 🧺 9. Remove all k3d infra (careful: deletes ALL k3d infra)
k3d cluster delete ${CLUSTER_NAME} || true
# 🧺 10. Remove all kubernetes workloads (careful: deletes ALL kubernetes workloads)
kubectl delete all --all --all-namespaces 2> /dev/null || true && \
rm -rf ~/.kube/config || true

echo -e "\\n❗💥💥 NUKED 💥💥❗"
