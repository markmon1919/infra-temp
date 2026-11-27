# ========================================
#	🎨 CLI Colors
# ========================================
GRE := \033[0;32m
CYN := \033[0;36m
YEL := \033[1;33m
ORA := \033[38;5;208m
MAG := \033[0;35m
BLU := \033[94m
RED := \033[0;31m
LRED := \033[91m
LGRE := \033[92m
LCYN := \033[96m
LYEL := \033[93m
LMAG := \033[95m
WHTE := \033[97m
DGRY := \033[90m
BOLD := \033[1m
RES := \033[0m

export GRE CYN YEL ORA MAG BLU RED LRED LGRE LCYN LYEL LMAG WHTE DGRY BOLD RES

# ======================================================
#   👤 Git Repository Details
# =====================================================
GIT_URL := $(shell git --git-dir=$(PWD)/.git --work-tree=$(PWD) remote get-url origin)
GIT_REPO := $(shell echo $(GIT_URL) | cut -d / -f2 | cut -d . -f1)
GIT_ORG := $(shell echo $(GIT_URL) | cut -d : -f2 | cut -d'/' -f1)
GIT_USER := $(shell git --git-dir=$(PWD)/.git --work-tree=$(PWD) config user.name)
GIT_EMAIL := $(shell git --git-dir=$(PWD)/.git --work-tree=$(PWD) config user.email)
GIT_BRANCH := $(shell git --git-dir=$(PWD)/.git --work-tree=$(PWD) rev-parse --abbrev-ref HEAD)

export GIT_REPO
# ======================================================
#   🖥️ Host Operating-System Compatibility
# =====================================================
ifeq ($(shell uname -s),Darwin)
    TIMEZONE := $(shell sudo systemsetup -gettimezone | awk '{print $$3}')
    SED_INLINE := -i ''
    interface := $(shell route get default 2>/dev/null | awk '/interface:/ {print $$2}')
    HOST_IP := $(shell ipconfig getifaddr "$(interface)")
    HOST_GATEWAY_IP := $(shell route -n get default | awk '/gateway/ {print $$2}')
else ifeq ($(shell uname -s),Linux)
    TIMEZONE := $(shell timedatectl show -p Timezone --value)
    SED_INLINE := -i
    interface := $(shell ip route | awk '/default/ {print $$5; exit}')
    HOST_IP := $(shell ip -4 addr show "$(interface)" | awk '/inet / {print $$2}' | cut -d/ -f1)
    HOST_GATEWAY_IP := $(shell ip route | awk '/default/ {print $$3; exit}')
    ifneq ($(HOST_GATEWAY_IP),)
        HOST_ALIAS_FLAG := --host-alias $(HOST_GATEWAY_IP):host.docker.internal
    endif
else
    $(error ❌ Unsupported OS: $(shell uname -s))
endif

export TIMEZONE HOST_IP HOST_GATEWAY_IP HOST_ALIAS_FLAG SED_INLINE
# ======================================================
#   🏗️ Host Architure Build Support
# =====================================================
ARCH := $(shell uname -m)
ifneq ($(filter aarch64 arm64,$(ARCH)),)
    ARCH := arm64
    arch_color := $(ORA)$(ARCH)$(RES)
else ifneq ($(filter x86_64 amd64,$(ARCH)),)
    ARCH := amd64
    arch_color := $(MAG)$(ARCH)$(RES)
else
    $(error ❌ Unsupported arch: $(ARCH))
endif

export ARCH arch_color
# ======================================================
#	💾 Load ENV File 
#	(No export ENV file when running inside pipeline)
# ======================================================
ENV_FILE ?= $(PWD)/.env
ifneq (,$(wildcard $(ENV_FILE)))
ifndef CI
    override GIT_REPO := $(GIT_REPO)
    override TIMEZONE := $(TIMEZONE)
    include $(ENV_FILE)
    export $(shell sed 's/=.*//' $(ENV_FILE)) ENV_FILE
	ifeq ($(origin ENV),undefined)
        # normalize only if ENV is not overridden
        ENV := $(shell echo "$(ENVIRONMENT)" | tr A-Z a-z)
		ifneq ($(filter prod%,$(ENV)),)
            env_tags := $(WHTE)Production$(RES) ($(GRE)PROD$(RES))
            ENVIRONMENT := production
            TAG := prod
            DOMAIN_NAME := picto-sdn
            DOMAIN := $(DOMAIN_NAME).com
		else ifneq ($(filter dev%,$(ENV)),)
            env_tags := $(WHTE)Development$(RES) ($(BLU)DEV$(RES))
            ENVIRONMENT := development
            TAG := dev
            DOMAIN_NAME := picto-$(TAG)
            DOMAIN := $(DOMAIN_NAME).site
		else ifneq ($(filter st%,$(ENV)),)
            env_tags := $(WHTE)Staging$(RES) ($(LRED)STG$(RES))
            ENVIRONMENT := staging
            TAG := stg
            DOMAIN_NAME := picto-$(TAG)
            DOMAIN := $(TAG).localhost
		else ifneq ($(filter uat% test%,$(ENV)),)
            env_tags := $(WHTE)Testing$(RES) ($(YEL)UAT$(RES))
            ENVIRONMENT := testing
            TAG := uat
            DOMAIN_NAME := picto-$(TAG)
            DOMAIN := $(TAG).localhost
		else
            $(error ❌ No such environment: $(ENV))
		endif
	else
        # normalize only if ENVIRONMENT is not overridden
        ENVIRONMENT := $(shell echo "$(ENV)" | tr A-Z a-z)
		ifneq ($(filter prod%,$(ENVIRONMENT)),)
            env_tags := $(WHTE)Production$(RES) ($(GRE)PROD$(RES))
            ENVIRONMENT := production
            TAG := prod
            DOMAIN_NAME := picto-sdn
            DOMAIN := $(DOMAIN_NAME).com
		else ifneq ($(filter dev%,$(ENVIRONMENT)),)
            env_tags := $(WHTE)Development$(RES) ($(BLU)DEV$(RES))
            ENVIRONMENT := development
            TAG := dev
            DOMAIN_NAME := picto-$(TAG)
            DOMAIN := $(DOMAIN_NAME).site
		else ifneq ($(filter st%,$(ENVIRONMENT)),)
            env_tags := $(WHTE)Staging$(RES) ($(LRED)STG$(RES))
            ENVIRONMENT := staging
            TAG := stg
            DOMAIN_NAME := picto-$(TAG)
            DOMAIN := $(TAG).localhost
		else ifneq ($(filter uat% test%,$(ENVIRONMENT)),)
            env_tags := $(WHTE)Testing$(RES) ($(YEL)UAT$(RES))
            ENVIRONMENT := testing
            TAG := uat
            DOMAIN_NAME := picto-$(TAG)
            DOMAIN := $(TAG).localhost
		else
            $(error ❌ No such environment: $(ENVIRONMENT))
		endif
	endif

# =====================================================
#   ☸️ Kubernetes Config
# =====================================================
	ifneq ($(filter true,$(shell echo "$(KUBE_ENV)" | tr A-Z a-z)),)
		ifneq ($(filter prod%,$(ENVIRONMENT)),)
            CLUSTER_NAME := $(GIT_REPO)
		else
            CLUSTER_NAME := $(GIT_REPO)-$(TAG)
		endif
       K3S_VER := $(shell k3d version | grep ^k3s | awk '{print $$3}')
       ARGOCD_SECRET := $(shell htpasswd -nbBC 10 "" $(ARGOCD_PASSWORD) | tr -d ':\n' | sed 's/$2y/$2a/')
       ARGOCD_MANIFEST := gitops
       export K3S_VER ARGOCD_SECRET ARGOCD_MANIFEST
# =====================================================
#   🪣 Storage Details
# =====================================================
		ifneq ($(filter prod%,$(ENVIRONMENT)),)
            AWS_BUCKET := $(GIT_REPO)-bucket
            AWS_URL_HOSTNAME := s3-api.$(DOMAIN)
		else ifneq ($(filter dev%,$(ENV)),)
            AWS_BUCKET := $(GIT_REPO)-$(TAG)-bucket
            AWS_URL_HOSTNAME := s3-api.$(DOMAIN)
		else
            AWS_BUCKET := $(GIT_REPO)-$(TAG)-bucket
            AWS_URL_HOSTNAME := s3-api.$(HOST_IP).nip.io
		endif
        AWS_ENDPOINT_PORT := 9000
        AWS_ENDPOINT := http://minio.$(GIT_REPO).svc.cluster.local:$(AWS_ENDPOINT_PORT)
        AWS_URL := https://$(AWS_URL_HOSTNAME)
        AWS_DEFAULT_REGION := ap-southeast-1
        AWS_USE_PATH_STYLE_ENDPOINT := true
        APPS := $(shell \
          find "$(shell dirname $(shell pwd))" -maxdepth 2 -type d -name ".git" \
          | sed 's|/.git||' \
          | awk -F/ '{print $$NF}' \
          | paste -sd, - \
        )
	else
# =====================================================
#   ❌ Non-K8s Config
# =====================================================
        CLUSTER_NAME :=
        K3S_VER :=
        ARGOCD_SECRET :=
        ARGOCD_MANIFEST :=
        AWS_BUCKET :=
        AWS_URL_HOSTNAME :=
        AWS_ENDPOINT_PORT :=
        AWS_ENDPOINT :=
        AWS_URL :=
        AWS_DEFAULT_REGION :=
        AWS_USE_PATH_STYLE_ENDPOINT := false
        APPS :=
		ifneq ($(filter false,$(shell echo "$(KUBE_ENV)" | tr A-Z a-z)),)
            $(info KUBE_ENV: $(KUBE_ENV))
		else
            $(info ❌ No such environment: $(KUBE_ENV))
		endif
	endif
	
    # --- Add S3 API to hosts file (dev environment) --- #
# 	ifneq ($(filter dev%,$(ENV)),)
# 	    ifeq ($(shell grep -c "$(AWS_URL_HOSTNAME)" /etc/hosts),0)
#             $(info 🔧 Adding $(AWS_URL_HOSTNAME) to /etc/hosts)
#             $(shell sudo sed $(SED_INLINE) -E \
# 			    "s|^(127\.0\.0\.1[[:space:]]+localhost.*)|\1 $(AWS_URL_HOSTNAME)|" /etc/hosts)
# # 			$(shell sudo grep -q "[[:space:]]$(AWS_URL_HOSTNAME)$$" /etc/hosts || \
# # 	            sudo sed $(SED_INLINE) -E "s/^(127\\.0\\.0\\.1[[:space:]]+localhost.*)/\\1 $(AWS_ENDPOINT)/" /etc/hosts)
# 		endif
# 	else
# 		ifeq ($(shell grep -c "s3-api.localhost" /etc/hosts),1)
#             $(info 🧹 Removing s3-api.localhost from /etc/hosts)
#             $(shell sudo sed $(SED_INLINE) -E \
#                 "s/(127\\.0\\.0\\.1[[:space:]]+localhost)[[:space:]]+s3-api\\.localhost/\\1/" /etc/hosts)
# # 			$(shell sudo sed $(SED_INLINE) -E "s|(127\.0\.0\.1[[:space:]]+localhost)[[:space:]]+s3-api\.localhost|\1|" /etc/hosts)
# 		endif
# 	endif

    # --- Ensure .env contains new values --- #
    ifeq ($(shell grep -c "^APPS=" $(ENV_FILE)),0)
	    $(shell printf "APPS=$(APPS)\n%s" "$$(cat $(ENV_FILE))" > $(ENV_FILE).tmp ; \
		mv $(ENV_FILE).tmp $(ENV_FILE))
    else
        $(shell sed $(SED_INLINE) -e 's|^APPS=.*|APPS=$(APPS)|' $(ENV_FILE))
    endif
    ifeq ($(shell grep -c "^AWS_USE_PATH_STYLE_ENDPOINT=" $(ENV_FILE)),0)
	    $(shell printf "AWS_USE_PATH_STYLE_ENDPOINT=$(AWS_USE_PATH_STYLE_ENDPOINT)\n%s" "$$(cat $(ENV_FILE))" > $(ENV_FILE).tmp ; \
		mv $(ENV_FILE).tmp $(ENV_FILE))
    else
        $(shell sed $(SED_INLINE) -e 's|^AWS_USE_PATH_STYLE_ENDPOINT=.*|AWS_USE_PATH_STYLE_ENDPOINT=$(AWS_USE_PATH_STYLE_ENDPOINT)|' $(ENV_FILE))
    endif
    ifeq ($(shell grep -c "^AWS_DEFAULT_REGION=" $(ENV_FILE)),0)
	    $(shell printf "AWS_DEFAULT_REGION=$(AWS_DEFAULT_REGION)\n%s" "$$(cat $(ENV_FILE))" > $(ENV_FILE).tmp ; \
		mv $(ENV_FILE).tmp $(ENV_FILE))
    else
        $(shell sed $(SED_INLINE) -e 's|^AWS_DEFAULT_REGION=.*|AWS_DEFAULT_REGION=$(AWS_DEFAULT_REGION)|' $(ENV_FILE))
    endif
    ifeq ($(shell grep -c "^AWS_ENDPOINT_PORT=" $(ENV_FILE)),0)
	    $(shell printf "AWS_ENDPOINT_PORT=$(AWS_ENDPOINT_PORT)\n%s" "$$(cat $(ENV_FILE))" > $(ENV_FILE).tmp ; \
		mv $(ENV_FILE).tmp $(ENV_FILE))
    else
        $(shell sed $(SED_INLINE) -e 's|^AWS_ENDPOINT_PORT=.*|AWS_ENDPOINT_PORT=$(AWS_ENDPOINT_PORT)|' $(ENV_FILE))
    endif
    ifeq ($(shell grep -c "^AWS_ENDPOINT=" $(ENV_FILE)),0)
	    $(shell printf "AWS_ENDPOINT=$(AWS_ENDPOINT)\n%s" "$$(cat $(ENV_FILE))" > $(ENV_FILE).tmp ; \
		mv $(ENV_FILE).tmp $(ENV_FILE))
    else
        $(shell sed $(SED_INLINE) -e 's|^AWS_ENDPOINT=.*|AWS_ENDPOINT=$(AWS_ENDPOINT)|' $(ENV_FILE))
    endif
    ifeq ($(shell grep -c "^AWS_URL=" $(ENV_FILE)),0)
	    $(shell printf "AWS_URL=$(AWS_URL)\n%s" "$$(cat $(ENV_FILE))" > $(ENV_FILE).tmp ; \
		mv $(ENV_FILE).tmp $(ENV_FILE))
    else
        $(shell sed $(SED_INLINE) -e 's|^AWS_URL=.*|AWS_URL=$(AWS_URL)|' $(ENV_FILE))
    endif
    ifeq ($(shell grep -c "^AWS_BUCKET=" $(ENV_FILE)),0)
	    $(shell printf "AWS_BUCKET=$(AWS_BUCKET)\n%s" "$$(cat $(ENV_FILE))" > $(ENV_FILE).tmp ; \
		mv $(ENV_FILE).tmp $(ENV_FILE))
    else
        $(shell sed $(SED_INLINE) -e 's|^AWS_BUCKET=.*|AWS_BUCKET=$(AWS_BUCKET)|' $(ENV_FILE))
    endif
    ifeq ($(shell grep -c "^TIMEZONE=" $(ENV_FILE)),0)
	    $(shell printf "TIMEZONE=$(TIMEZONE)\n%s" "$$(cat $(ENV_FILE))" > $(ENV_FILE).tmp ; \
		mv $(ENV_FILE).tmp $(ENV_FILE))
    else
        $(shell sed $(SED_INLINE) -e 's|^TIMEZONE=.*|TIMEZONE=$(TIMEZONE)|' $(ENV_FILE))
    endif
    ifeq ($(shell grep -c "^DOMAIN=" $(ENV_FILE)),0)
	    $(shell printf "DOMAIN=$(DOMAIN)\n%s" "$$(cat $(ENV_FILE))" > $(ENV_FILE).tmp ; \
		mv $(ENV_FILE).tmp $(ENV_FILE))
    else
        $(shell sed $(SED_INLINE) -e 's|^DOMAIN=.*|DOMAIN=$(DOMAIN)|' $(ENV_FILE))
    endif
    ifeq ($(shell grep -c "^DOMAIN_NAME=" $(ENV_FILE)),0)
	    $(shell printf "DOMAIN_NAME=$(DOMAIN_NAME)\n%s" "$$(cat $(ENV_FILE))" > $(ENV_FILE).tmp ; \
		mv $(ENV_FILE).tmp $(ENV_FILE))
    else
        $(shell sed $(SED_INLINE) -e 's|^DOMAIN_NAME=.*|DOMAIN_NAME=$(DOMAIN_NAME)|' $(ENV_FILE))
    endif
    ifeq ($(shell grep -c "^TAG=" $(ENV_FILE)),0)
	    $(shell printf "TAG=$(TAG)\n%s" "$$(cat $(ENV_FILE))" > $(ENV_FILE).tmp ; \
		mv $(ENV_FILE).tmp $(ENV_FILE))
    else
        $(shell sed $(SED_INLINE) -e 's|^TAG=.*|TAG=$(TAG)|' $(ENV_FILE))
    endif
    ifeq ($(shell grep -c "^ENVIRONMENT=" $(ENV_FILE)),0)
	    $(shell printf "ENVIRONMENT=$(ENVIRONMENT)\n%s" "$$(cat $(ENV_FILE))" > $(ENV_FILE).tmp ; \
		mv $(ENV_FILE).tmp $(ENV_FILE))
    else
        $(shell sed $(SED_INLINE) -e 's|^ENVIRONMENT=.*|ENVIRONMENT=$(ENVIRONMENT)|' $(ENV_FILE))
    endif
    ifeq ($(shell grep -c "^K3S_VER=" $(ENV_FILE)),0)
        $(shell printf "K3S_VER=$(K3S_VER)\n%s" "$$(cat $(ENV_FILE))" > $(ENV_FILE).tmp ; \
        mv $(ENV_FILE).tmp $(ENV_FILE))
    else
        $(shell sed $(SED_INLINE) -e 's|^K3S_VER=.*|K3S_VER=$(K3S_VER)|' $(ENV_FILE))
    endif
    ifeq ($(shell grep -c "^CLUSTER_NAME=" $(ENV_FILE)),0)
	    $(shell printf "CLUSTER_NAME=$(CLUSTER_NAME)\n%s" "$$(cat $(ENV_FILE))" > $(ENV_FILE).tmp ; \
		mv $(ENV_FILE).tmp $(ENV_FILE))
    else
        $(shell sed $(SED_INLINE) -e 's|^CLUSTER_NAME=.*|CLUSTER_NAME=$(CLUSTER_NAME)|' $(ENV_FILE))
    endif
    ifeq ($(shell grep -c "^GIT_REPO=" $(ENV_FILE)),0)
	    $(shell printf "GIT_REPO=$(GIT_REPO)\n%s" "$$(cat $(ENV_FILE))" > $(ENV_FILE).tmp ; \
		mv $(ENV_FILE).tmp $(ENV_FILE))
    else
        $(shell sed $(SED_INLINE) -e 's|^GIT_REPO=.*|GIT_REPO=$(GIT_REPO)|' $(ENV_FILE))
    endif

    export $(shell sed 's/=.*//' $(ENV_FILE)) ENV_FILE  # re-export env file (include generated)
endif
else
    $(error ❌ ENV file not found: $(ENV_FILE))
endif


.PHONY: host-setup dns certs tls cloudflared argocd-create argocd-sync \
		docker-host docker-build docker-build-multiarch docker-run docker-clean load-images push-dockerhub push-local registry \
		create-cluster delete-cluster deploy rollout manifest registry-secret teardown destroy complete \
		status describe get logs ssh db-connection-test db-show-all port-forward banner color-test

# --- Host --- #
host-setup:
	@./scripts/setup.sh
dns:
	@echo "$(CYN)== $(LYEL)DNS SETUP START $(CYN)==$(RES)"
	@echo "$(YEL)>>$(WHTE) Installing dnsmasq$(RES)"
	@sudo apt update
	@sudo apt install dnsmasq -y
	@echo "$(YEL)>>$(WHTE) Fixing inotify & file descriptor limits$(RES)"
	@sudo sysctl -w fs.inotify.max_user_watches=524288
	@sudo sysctl -w fs.inotify.max_user_instances=1024
	@printf "fs.inotify.max_user_watches=524288\nfs.inotify.max_user_instances=1024\n" \
		| sudo tee /etc/sysctl.d/99-inotify.conf > /dev/null
	@sudo sysctl --system
	@echo "$(YEL)>>$(WHTE) Disabling systemd-resolved$(RES)"
	@sudo systemctl disable --now systemd-resolved || true
	@echo "$(YEL)>>$(WHTE) Configuring resolv.conf to use local dnsmasq$(RES)"
	@sudo chattr -i /etc/resolv.conf 2>/dev/null || true
	@sudo rm -f /etc/resolv.conf
	@echo "nameserver 127.0.0.1" | sudo tee /etc/resolv.conf > /dev/null
	@sudo chattr +i /etc/resolv.conf
	@echo "$(YEL)>>$(WHTE) Configuring dnsmasq$(RES)"
	@printf "listen-address=127.0.0.1,%s\nbind-interfaces\naddress=/.%s/%s\nserver=1.1.1.1\nserver=8.8.8.8\ncache-size=1000\ndomain-needed\nbogus-priv\n" \
		"$(HOST_IP)" "$(DOMAIN)" "$(HOST_IP)" \
		| sudo tee /etc/dnsmasq.d/picto.conf > /dev/null
	@echo "$(YEL)>>$(WHTE) Restarting dnsmasq$(RES)"
	@sudo systemctl restart dnsmasq
	@sudo systemctl status dnsmasq --no-pager
	@echo "$(YEL)>>$(WHTE) Allowing DNS through firewall$(RES)"
	@sudo ufw allow 53/udp || true
	@sudo ufw allow 53/tcp || true
	@echo "$(YEL)>>$(WHTE) Ensuring resolv.conf tmpfs entry exists in fstab$(RES)"
	@if ! grep -q "^tmpfs[[:space:]]\+/etc/resolv.conf" /etc/fstab; then \
		echo "tmpfs /etc/resolv.conf tmpfs defaults,size=1k 0 0" | sudo tee -a /etc/fstab > /dev/null; \
		echo "$(BLU)>> Entry added to /etc/fstab$(RES)"; \
	else \
		echo "$(RED)>> Entry already exists in /etc/fstab$(RES)"; \
	fi
	@echo "$(CYN)== $(LYEL)DNS SETUP COMPLETE $(CYN)==$(RES)"
certs:
	@mkcert -install
	@mkcert -cert-file .$(CERTS_PATH)/$(DOMAIN_NAME)-cert.pem \
			-key-file  .$(CERTS_PATH)/$(DOMAIN_NAME)-key.pem \
		$(DOMAIN) "*.$(DOMAIN)" \
		s3.$(DOMAIN) s3-api.$(DOMAIN) "*.s3-api.$(DOMAIN)" \
		localhost "*.localhost" \
		s3.localhost s3-api.localhost "*.s3-api.localhost" \
		nip.io "*.nip.io" \
		s3.$(HOST_IP).nip.io s3-api.$(HOST_IP).nip.io "*.s3-api.$(HOST_IP).nip.io"
	@mkdir -p ~/.mc/certs/CAs/
	@sudo cp "$(shell mkcert -CAROOT)"/* ~/.mc/certs/CAs/
tls:
	@kubectl -n $(GIT_REPO) get secret $(DOMAIN_NAME)-tls \
		-o jsonpath='{.data.tls\.crt}' | base64 -d \
		| openssl x509 -noout -text | grep -A1 "Subject Alternative Name" \
		| sed -e 's/DNS:/\nDNS: /g'
cloudflared:
	@./cloudflared/setup.sh
argocd-create:
	@if [ "$(KUBE_ENV)" != "true" ]; then \
		echo "❌ Creating $(MAG)Argo CD$(RES) application is only allowed for kubernetes environment"; \
		exit 1; \
	fi
	@argocd login argo-cd.$(DOMAIN) \
		--username admin \
		--password $(ARGOCD_PASSWORD) \
		--grpc-web \
		--insecure || { echo "❌ ArgoCD login failed"; exit 1; }
	@argocd repo add $(GIT_URL) \
		--ssh-private-key-path ~/.ssh/pictosdn-dev \
		|| echo "Repo already added or failed, skipping..."
	@echo "$(APPS)" | tr ',' '\n' | while read chart; do \
		chart=$$(echo $$chart | xargs); \
		[ -z "$$chart" ] && continue; \
		branch=$$(cd ../$$chart && git rev-parse --abbrev-ref HEAD && cd ../$(GIT_REPO)); \
		case "$$branch" in \
			main|master) branch_colored=$$(echo "$(GRE)$$branch$(RES)");; \
			dev|develop) branch_colored=$$(echo "$(LYEL)$$branch$(RES)");; \
			"") branch_colored="";; \
			*) branch_colored=$$(echo "$(ORA)$$branch$(RES)");; \
		esac; \
		echo "\n→ $(BLU)Creating ArgoCD app $(LMAG)$$chart $$branch_colored$(WHTE)...$(RES)"; \
		argocd app create $$chart \
			--repo $(GIT_URL) \
			--path $(ARGOCD_MANIFEST)/$$chart \
			--dest-server https://kubernetes.default.svc \
			--dest-namespace $$chart \
			--revision $(GIT_BRANCH) \
			--upsert || echo "Application $(MAG)$$chart$(RES) may already exist, skipping."; \
	done
	@$(MAKE) job="Argo CD App Create" banner
argocd-sync:
	@if [ "$(KUBE_ENV)" != "true" ]; then \
		echo "❌ Syncing Argo CD application is only allowed for kubernetes environment"; \
		exit 1; \
	fi
	@argocd login argo-cd.$(DOMAIN) \
		--username admin \
		--password $(ARGOCD_PASSWORD) \
		--grpc-web \
		--insecure || { echo "❌ ArgoCD login failed"; exit 1; }
	@echo "$(APPS)" | tr ',' '\n' | while read chart; do \
		chart=$$(echo $$chart | xargs); \
		[ -z "$$chart" ] && continue; \
		echo "\n→ $(ORA)Syncing ArgoCD app $(LMAG)$$chart$(WHTE)...$(RES)"; \
		argocd app get $$chart --refresh; \
		argocd app diff $$chart; \
		if [ $$? -ne 0 ]; then \
			cd ../$$chart; \
			$(MAKE) docker-build; \
			$(MAKE) push-local; \
			cd -; \
		fi; \
		argocd app sync $$chart --prune; \
	done
	@$(MAKE) job="Argo CD App Sync" banner

# --- Docker --- #
docker-host:
	@DOCKER_HOST=$$(docker context show); \
	echo "";\
	docker context ls; \
	if [ "$$DOCKER_HOST" = "orbstack" ]; then \
		echo "\\n$(DGRY)Docker Host$(RES) $(YEL)>>$(RES) $(BOLD)$(LMAG)OrbStack$(RES) 🟣\\n"; \
	else \
		echo "\\n$(DGRY)Docker Host$(RES) $(YEL)>>$(RES) $(BOLD)$(BLU)$$DOCKER_HOST$(RES) 🐳\\n"; \
	fi
docker-build: docker-host
	@BUILDER=singlearch ./scripts/docker_build.sh
	@$(MAKE) load-images
	@$(MAKE) job="Docker Build Single-Arch" banner
docker-build-multiarch: docker-host
	@BUILDER=multiarch ./scripts/docker_build.sh
	@$(MAKE) job="Docker Build Multi-Arch" banner
docker-run:
	@./scripts/docker_run.sh
	@$(MAKE) job="Docker Run" banner
docker-clean: docker-host
	@docker compose -p $(GIT_REPO) down -v
	@docker image ls --format "{{ .Repository }}:{{ .Tag }}" \
	  | grep '^localhost:$(CONTAINER_REGISTRY_LOCAL_PORT)/' \
	  | while read img; do \
	  	  echo "Removing Image: $$img"; \
	      docker image inspect "$$img" >/dev/null 2>&1 && docker rmi "$$img"; \
	    done || true
	@$(MAKE) job="Docker Clean" banner
load-images:
	@docker buildx bake \
		--file ./docker-compose.yaml \
		--set "*.platform=linux/$(ARCH)" \
		--load
	@$(MAKE) job="Load Images" banner
push-dockerhub:
	@if [ -z "$(filter prod%,$(ENV) $(ENVIRONMENT))" ]; then \
		echo "❌ Pushing to $(BLU)Docker Hub$(RES) is only allowed for $(GRE)Productin$(RES)"; \
		exit 1; \
	fi
	@REGISTRY=dockerhub ./scripts/docker_push.sh || true
# 	@$(MAKE) registry
	@$(MAKE) job="Push Docker Hub" banner
push-local:
	@REGISTRY=local ./scripts/docker_push.sh || true
	@$(MAKE) registry
	@$(MAKE) job="Push Local Registry" banner
registry:
	@./scripts/registry.sh

# --- Kubernetes|K8s --- #
create-cluster:
	@./scripts/k8s_build.sh
	@$(MAKE) registry
	@$(MAKE) job="K8s Create Cluster" banner
delete-cluster: docker-host
	@k3d cluster delete $(CLUSTER_NAME) || true
	@$(MAKE) job="K8s Delete Cluster" banner
deploy:
	@./scripts/deploy.sh
	@$(MAKE) job="Deploy" banner
rollout: #manifest
	@CMD=$(word 2,$(MAKECMDGOALS)); \
	if [ -z "$$CMD" ] || [ "$$CMD" = "rollout" ]; then \
		echo "❌ Missing rollout command (restart|status)"; \
		echo "👉 Usage: make rollout restart   OR   make rollout status"; \
		exit 1; \
	fi; \
	echo "🔄 Running $(CYN)kubectl rollout $(LYEL)$$CMD$(RES): ($(WHTE)namespace$(RES) $(ORA)$(GIT_REPO)$(RES))"; \
	kubectl -n $(GIT_REPO) rollout $$CMD deployment,statefulset,daemonset; \
	echo "\\n✅ Done."
	@$(MAKE) job="Rollout" banner
manifest:
	@bash ./scripts/render_manifests.sh
	@git add . && git commit -m 'Generate Manifest' && git push
	@$(MAKE) job="Render Manifest" banner
registry-secret:
	@kubectl create namespace $(GIT_REPO) || true
	@kubectl -n $(GIT_REPO) get secret $(CONTAINER_REGISTRY_SECRET) >/dev/null 2>&1 || \
	kubectl create secret docker-registry $(CONTAINER_REGISTRY_SECRET) \
	  -n $(GIT_REPO) \
	  --docker-server=localhost:$(CONTAINER_REGISTRY_LOCAL_PORT) \
	  --docker-username=$(CONTAINER_REGISTRY_USERNAME) \
	  --docker-password=$(CONTAINER_REGISTRY_PASSWORD) \
	  --dry-run=client -o yaml | kubectl apply -f - || true
teardown: docker-host
	@helm uninstall rancher -n cattle-system || true
	@helm uninstall argocd -n $(GIT_REPO) || true
	@helm uninstall minio -n $(GIT_REPO) || true
	@helm uninstall $(GIT_REPO) -n $(GIT_REPO) || true
	@kubectl delete all --all -n cattle-system
	@kubectl delete all --all -n $(GIT_REPO)
	@kubectl delete namespace cattle-system --wait
	@kubectl delete namespace $(GIT_REPO) --wait
# 	@kubectl get crd | awk '{print $1}' | xargs kubectl delete crd || true
	@$(MAKE) job="Teardown" banner
destroy: docker-host
	@./scripts/destroy.sh
complete: docker-build docker-run push-local create-cluster deploy

# --- Debugging --- #
status:
	@kubectl -n $(GIT_REPO) get all
describe:
	@echo "🔍 Detecting resource type..."
	@if [ -n "$(pod)" ]; then TYPE=pod; VALUE="$(pod)"; \
	elif [ -n "$(app)" ]; then TYPE=app; VALUE="$(app)"; \
	elif [ -n "$(deploy)" ]; then TYPE=deploy; VALUE="$(deploy)"; \
	elif [ -n "$(svc)" ]; then TYPE=svc; VALUE="$(svc)"; \
	elif [ -n "$(ingress)" ]; then TYPE=ingress; VALUE="$(ingress)"; \
	else \
		echo "❌ Usage: make describe pod=<name> | app=<name> | deploy=<name> | svc=<name> | ingress=<name>"; \
		exit 1; \
	fi; \
	\
	if [ "$$TYPE" = "pod" ]; then CMD="kubectl get pods -A --no-headers"; \
	elif [ "$$TYPE" = "deploy" ] || [ "$$TYPE" = "app" ]; then CMD="kubectl get deploy -A --no-headers"; \
	elif [ "$$TYPE" = "svc" ]; then CMD="kubectl get svc -A --no-headers"; \
	elif [ "$$TYPE" = "ingress" ]; then CMD="kubectl get ingress -A --no-headers"; \
	fi; \
	\
	LINE=$$($$CMD | grep -i -m1 "$$VALUE"); \
	if [ -z "$$LINE" ]; then echo "❌ No $$TYPE found containing: $$VALUE"; exit 1; fi; \
	\
	NAMESPACE=$$(echo "$$LINE" | awk '{print $$1}'); \
	NAME=$$(echo "$$LINE" | awk '{print $$2}'); \
	echo "📘 Describing $(LYEL)$$TYPE$(RES): $(BLU)$$NAME$(RES) ($(WHTE)namespace$(RES) $(ORA)$$NAMESPACE$(RES))"; \
	\
	if [ "$$TYPE" = "ingress" ]; then \
		kubectl -n $$NAMESPACE describe ingress $$NAME; \
	elif [ "$$TYPE" = "svc" ]; then \
		kubectl -n $$NAMESPACE describe svc $$NAME; \
	elif [ "$$TYPE" = "deploy" ] || [ "$$TYPE" = "app" ]; then \
		kubectl -n $$NAMESPACE describe deploy $$NAME; \
	else \
		kubectl -n $$NAMESPACE describe pod $$NAME; \
	fi
get:
	@ARG1="$(word 2,$(MAKECMDGOALS))"; \
	ARG2="$(word 3,$(MAKECMDGOALS))"; \
	\
	if [ "$$ARG1" != "all" ]; then \
		TYPE="$$ARG1"; \
		FORMAT="$$ARG2"; \
		if [ -z "$$FORMAT" ]; then \
			kubectl -n $(GIT_REPO) get "$$TYPE"; \
			exit 0; \
		fi; \
		echo "📦 Get $(CYN)$$TYPE$(RES) (namespace: $(ORA)$(GIT_REPO)$(RES))"; \
		kubectl -n $(GIT_REPO) get "$$TYPE" -o "$$FORMAT"; \
		exit 0; \
	fi; \
	\
	if [ "$$ARG1" = "all" ]; then \
		if [ -z "$$ARG2" ]; then \
			echo "❌ Missing resource type. Example: make get all pod"; \
			exit 1; \
		fi; \
		TYPE="$$ARG2"; \
		echo "🌏 Get ALL namespaces: $(CYN)$$TYPE$(RES)"; \
		kubectl get "$$TYPE" -A; \
	fi
logs:
	@if [ -z "$(word 2,$(MAKECMDGOALS))" ]; then \
		echo "❌ Usage: make logs <substring>"; \
		exit 1; \
	fi; \
	TARGET="$(word 2,$(MAKECMDGOALS))"; \
	echo "🔍 Searching for pod matching: $(DGRY)$$TARGET$(RES)"; \
	\
	LINE=$$(kubectl get pods -A --no-headers | grep -i -m1 "$$TARGET"); \
	if [ -z "$$LINE" ]; then \
		echo "❌ No pod found containing: $$TARGET"; \
		exit 1; \
	fi; \
	\
	POD=$$(kubectl -n $(GIT_REPO) get pods --no-headers | grep -i -m1 "$$TARGET" | awk '{print $$1}'); \
	echo "📦 Checking logs: $(CYN)$$POD$(RES) ($(WHTE)namespace$(RES): $(ORA)$(GIT_REPO)$(RES))"; \
	kubectl -n $(GIT_REPO) logs $$POD -f --tail=100
%::
	@:
ssh:
	@if [ -z "$(word 2,$(MAKECMDGOALS))" ]; then \
		echo "❌ Usage: make ssh <substring>"; \
		exit 1; \
	fi; \
	TARGET="$(word 2,$(MAKECMDGOALS))"; \
	if echo "$$TARGET" | grep -q "mysql"; then \
		\
		LINE=$$(docker ps | grep -i -m1 "$$TARGET"); \
		if [ -z "$$LINE" ]; then \
			echo "❌ No comtainer found containing: $$TARGET"; \
			exit 1; \
		fi; \
		\
		echo "🧱 Exec into $(LCYN)$$CONT$(RES) ($(WHTE)MYSQL_PORT$(RES): $(LRED)$$MYSQL_PORT$(RES))"; \
		docker exec -it mysql bash -c " \
			mysql -h $(MYSQL_HOST) -u $(MYSQL_USERNAME) -p$(MYSQL_PASSWORD) -e \"SHOW DATABASES\"; \
			exec mysql -h $(MYSQL_HOST) -u $(MYSQL_USERNAME) -p$(MYSQL_PASSWORD)"; \
		exit 0; \
	else \
		echo "🔍 Searching for pod matching: $(DGRY)$$TARGET$(RES)"; \
		\
		LINE=$$(kubectl get pods -A --no-headers | grep -i -m1 "$$TARGET"); \
		if [ -z "$$LINE" ]; then \
			echo "❌ No pod found containing: $$TARGET"; \
			exit 1; \
		fi; \
		\
		POD=$$(kubectl -n $(GIT_REPO) get pods --no-headers | grep -i -m1 "$$TARGET" | awk '{print $$1}'); \
		echo "📦 Exec into pod: $(MAG)$$POD$(RES) ($(WHTE)namespace$(RES): $(ORA)$(GIT_REPO)$(RES))"; \
		if echo "$$POD" | grep -q "redis"; then \
			kubectl -n $(GIT_REPO) exec -it $$POD -- sh; \
			exit 0; \
		else \
			kubectl -n $(GIT_REPO) exec -it $$POD -- bash; \
			exit 0; \
		fi; \
	fi
%::
	@:
db-connection-test:
	@CONTAINER=$$(docker container ps --format '{{.Names}}' | grep -i -m1 mysql$$); \
	if [ -z "$$CONTAINER" ]; then \
		echo "❌ No container found containing: mysql"; \
		exit 1; \
	fi; \
	\
	echo "📦 Exec into docker-container: $(MAG)$$CONTAINER$(RES)"; \
	echo "🧱 Checking $(LCYN)$$CONT$(RES) ($(WHTE)MYSQL_PORT$(RES): $(LRED)$$MYSQL_PORT$(RES))"; \
	docker exec $$CONTAINER mysql -u $(MYSQL_USERNAME) -p$(MYSQL_PASSWORD) -e \"SELECT VERSION(), USER(), @@hostname;\"
%::
	@:
db-show-all:
	@if [ -z "$(word 2,$(MAKECMDGOALS))" ]; then \
		echo "❌ Usage: make db-show-all <substring>"; \
		exit 1; \
	fi; \
	TARGET="$(word 2,$(MAKECMDGOALS))"; \
	echo "🔍 Searching for container matching: $(DGRY)$$TARGET$(RES)"; \
	\
	LINE=$$(docker container ps --format "{{ .Names }}" | grep -oE "$$TARGET"); \
	if [ -z "$$LINE" ]; then \
		echo "❌ No docker-container found: $$TARGET"; \
		exit 1; \
	fi; \
	\
	CONT=$$(echo "$$LINE" | awk '{print $$1}' | uniq); \
	echo "📦 Exec into docker-container: $(MAG)$$CONT$(RES)"; \
	echo "🧱 Checking $(LCYN)$$CONT$(RES) Database existence: ($(WHTE)MYSQL_DATABASE$(RES): $(LRED)$$MYSQL_DATABASE$(RES))"; \
	docker container exec $$CONT mysql -u $(MYSQL_USERNAME) -p$(MYSQL_PASSWORD) -e \"SHOW DATABASES; SELECT user FROM mysql.user;\"
%::
	@:
port-forward:
	@kubectl -n $(GIT_REPO) port-forward svc/$(GIT_REPO) 8080:8080

# # --- Tests --- #
# tests:
# 	PYTHONPATH=. TESTING=1 pytest ./tests/unit -qs
# tests-integration:
# 	PYTHONPATH=. TESTING=1 pytest ./tests/integration -qs
# tests-cluster:
# 	@if [ -z "$(CLUSTER_API_URL)" ]; then \
# 		echo "ERROR: Must pass CLUSTER_API_URL"; \
# 		echo "   Example: make tests-cluster CLUSTER_API_URL=http://mirror.localhost"; \
# 		exit 1; \
# 	fi
# 	PYTHONPATH=. CLUSTER_API_URL=$(CLUSTER_API_URL) pytest ./tests/cluster -qs

# # docker rmi after test testcontainers/ryuk:0.8.1  

banner:
	@echo ""
	@echo "$(CYN)───────────────────────────────────────────────$(RES)"
	@echo "	Summary [ $(YEL)$(job)$(RES) ]"
	@echo "  ⏰	$(LCYN)$(shell date '+%Y-%m-%d %H:%M:%S') $(LMAG)$(TIMEZONE)$(RES)"
	@echo "$(CYN)───────────────────────────────────────────────$(RES)"
	@echo "  🖥️   $(LYEL)Hostname|OS$(RES):		$(DGRY)$(shell hostname)$(RES) ($(RED)$(shell uname -s)$(RES))"
	@echo "  🏗️   $(LYEL)Platform|Arch$(RES):		$(DGRY)$(shell uname -p | tr a-z A-Z)$(RES) ($(arch_color))"
	@echo "  🛜  $(LYEL)IP Address|Gateway$(RES):	$(LCYN)$(HOST_IP)$(RES)|$(CYN)$(HOST_GATEWAY_IP)$(RES)"
	@echo "  🌍  $(LYEL)Environment$(RES):		$(env_tags)"
	@echo "  🌐  $(LYEL)Domain$(RES):			$(WHTE).$(DOMAIN)$(RES)"
	@echo "  🧬  $(GRE)Git Repository URL$(RES):	$(LMAG)$(GIT_URL)$(RES)"
	@echo "  🏢  $(GRE)Git Organization$(RES):		$(LMAG)$(GIT_ORG)$(RES)"
	@echo "  👤  $(GRE)Git User$(RES):			$(LMAG)$(GIT_USER)$(RES)"
	@echo "  ✉️   $(GRE)Git Email$(RES):		$(LMAG)$(GIT_EMAIL)$(RES)"
	@echo "  🧱  $(LCYN)Local Registry$(RES):		$(LGRE)localhost:$(CONTAINER_REGISTRY_LOCAL_PORT)/$(CONTAINER_REGISTRY_NAME)$(RES)"
	@echo "  🧩  $(LCYN)Local Registry URL$(RES):	$(LGRE)https://registry.$(DOMAIN)$(RES)"
	@echo "  🐳  $(LCYN)Docker Hub Registry$(RES):      $(LGRE)hub.docker.com/repository/docker/$(DOCKERHUB_REPO)$(RES)"
	@echo "  🪣  $(LRED)S3 Bucket$(RES):      		$(ORA)$(AWS_BUCKET)$(RES)"
	@echo "  🛢️   $(LRED)S3 Bucket Endpoint$(RES):      	$(ORA)$(AWS_ENDPOINT)$(RES)"
	@echo "  🧵  $(LRED)S3 Bucket URL$(RES):      	$(ORA)$(AWS_URL)$(RES)"
	@echo "  ☸️   $(BLU)K8s Cluster$(RES):		$(LYEL)k3d-$(CLUSTER_NAME)$(RES)"
	@echo "  🏷️   $(BLU)K8s Namespace$(RES):		$(LYEL)$(GIT_REPO)$(RES)"
	@echo ""
	@echo "$(CYN)───────────────────────────────────────────────$(RES)"

color-test:
	@echo ""
	@echo "	$(GRE)●	Green		●$(RES)"
	@echo "	$(LGRE)●	Light Green	●$(RES)"
	@echo "	$(CYN)●	Cyan		●$(RES)"
	@echo "	$(LCYN)●	Light Cyan	●$(RES)"
	@echo "	$(YEL)●	Yellow		●$(RES)"
	@echo "	$(LYEL)●	Light Yellow	●$(RES)"
	@echo "	$(ORA)●	Orange		●$(RES)"
	@echo "	$(MAG)●	Magenta		●$(RES)"
	@echo "	$(LMAG)●	Light Magenta	●$(RES)"
	@echo "	$(BLU)●	Blue		●$(RES)"
	@echo "	$(RED)●	Red		●$(RES)"
	@echo "	$(LRED)●	Light Red	●$(RES)"
	@echo "	$(GRY)●	Gray		●$(RES)"
	@echo "	$(DGRY)●	Dark Gray	●$(RES)"
	@echo "	$(WHTE)●	White		●$(RES)"
