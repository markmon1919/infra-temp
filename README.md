# 🏗️ picto-infra

**picto-infra** is the bare-metal infrastructure stack for hosting all edge Kubernetes workloads.  
It provides a unified environment for database, monitoring, registry, logstacks and cluster management — powering all app stacks.

---

## ⚙️ Overview

This repository defines and manages **host-level infrastructure** — running outside the Kubernetes (K3D) cluster — to provide:
- Persistent data storage (MySQL)
- Local image registry for fast deployments
- System-level metrics (Node Exporter)
- Monitoring stack (Prometheus + Grafana)
- Automated database backups
- Predefined K3D cluster setup and configs

---

## 🧩 Architecture Layout

🖥️ **Host (Bare Metal)**
│
├── 🐳 **Docker (Host Infrastructure Layer)**
│   ├── 🐬 **MySQL** → Persistent database for all app workloads
│   ├── 🧱 **Local Container Registry** → On-prem container image registry
│   ├── 🐳 **DockerHub Registry** → Cloud container image registry
│   ├── 🛜 **Omada Controller** → Network management and captive portal
│   ├── ☁️ **Cloudflared** → Resolve Public DNS
│   ├── 🗄️ **Node Exporter** → Exposes host system metrics for Prometheus
│   ├── 🧠 **MySQL Exporter** → Exposes database
metrics for Prometheus
│   └── ⏰ **Backup Cron Jobs** → Automated MySQL dumps & maintenance
│
└── ☸️ **K3D Cluster (Kubernetes-in-Docker)**
    ├── 📈 **Rancher** → Kubernetes Cluster IDE / manage and configure k8s
    ├── 🐙 **ArgoCD** → Kubernetes declarative deployment/GitHub repo commits/manifest files
    ├── 📦 **Storage**
    │   ├── 📜 MKCert CA Store → Certificate autority store 
    │   ├── 🪣 MinIO → On-prem files/object s3 bucket storage
    │   └── 🧮 Redis → Apps/in-cluster cache/session storage
    ├── 🌐 **Ingress Controller** → Exposes application service ports as ingress
    ├── 📈 **Prometheus** → Scrapes metrics from apps, exporters & host
    ├── 🌀 **Grafana** → Visualizes metrics & dashboards
    ├── 📚 **LogStacks**
    │   ├── 🕊️ Fluent Bit → Monitors kubernetes
    │   ├── 🔍 ElasticSearch → Log search/tracks data write throughput
    │   └── 📊 Kibana → Visualizes logs
    |
    └── 📱 **Application Workloads** (apps from other repos)
        ├── edtr
        ├── fmts 
        ├── hris
        └── dcms

---

## 🧬 Core Components

| Component | Type | Runs | Purpose |
|------------|------|------|----------|
| 🐳 **Docker** | Docker Engine (Linux) | Docker (Compose) | Builds containers supports multi-arch |
| 🟣 **OrbStack** | Docker Engine (macOS) | Docker (Compose) | Builds containers supports multi-arch (10x faster than Docker) |
| 🐬 **MySQL** | Database Host | Docker (Compose) | Persistent database for app services |
| 🛜 **Omada Controller** | Network Manager | Docker (Compose) | Network infrastructure configuration for TP-Link devices |
| ☁️ **Cloudflared** | Service Agent | Makefile | Service agent handler for domain origin from Cloudflare edge servers |
| 🧱 **Local Registry Store** | Container Registry Store | Docker (Compose) | Service store for container images hosted in local environment |
| 🧩 **Local Container Registry** | Container Registry | Inside K3D | Registry Page UI for local images |
| 🐳 **DockerHub Registry** | Container Registry | Cloud | Container registry hosted outside picto-infra |
| 🗄️ **Node Exporter** | Metrics Exporter | Docker (Compose) | Export host system metrics for node usage monitoring |
| 🧠 **MySQL Exporter** | Metrics Exporter | Docker (Compose) | Export database metrics for health monitoring |
| 🐮 **Rancher** | Kubernetes UI | Inside K3D | Manage and configure Kubernetes environment |
| 🐙 **Argo CD** | Kubernetes Deployment | Inside K3D | Uses manifest files declarative deployment and monitors recent merged code update from apps GitHub repos |
| 📜 **MKCert CA Store** | Certificate Authority Store | Inside K3D | Store for authorized keys and certificates |
| 🪣 **MinIO** | Object Storage | Inside K3D | S3 bucket managed per app for centralized file system storage, backups, versioning and security |
| 🧮 **Redis** | Cache | Inside K3D | Attached to each app for session and data caching to assist database performance, each app has initial 3 replicas with HPA. Redis clusters (master, slave, sentinels) |
| 🌐 **Ingress Controller** | Kubernetes Deployment | Inside K3D | Uses manifest files declarative deployment and monitors recent merged code update from apps GitHub repos |
| 📈 **Prometheus** | Metrics | Inside K3D | Cluster & service metrics collection |
| 🌀 **Grafana** | Dashboard | Inside K3D | Metrics dashboard visualization |
| 🕊️ **Fluent Bit** | Kubernetes Logs | Inside K3D | Moitors all logs from k8s environment |
| 🔎 **ElasticSearch** | Logstack | Inside K3D | Manage log sreams/search/tracks data write throughput |
| 📊 **Kibana** | Dashboard | Inside K3D | Logs dashboard visualization |
| ⏰ **Backups** | Host cron job | Docker (Compose) | Scheduled MySQL dumps |

---

## Architecture – High Level (Host vs Cluster)

```mermaid
flowchart TB
  %% =====================
  %% EXTERNAL
  %% =====================
  subgraph External["🖥️ External Services"]
    GitHub["👤 GitHub"]
    Cloudflare["🌍 CloudFlare"]
    DockerHub["🐳 DockerHub"]
  end

  %% =====================
  %% HOST LAYER
  %% =====================
  subgraph Host["🖥️ Bare-Metal Host"]
    subgraph DockerEngine["🏗️ Docker Engine"]
      Docker["🐳 Docker"]
      OrbStack["🟣 OrbStack"]
    end
    subgraph HostServices["📦 Host Services"]
      Cloudflared["☁️ Cloudflared"]
    end
    subgraph Containers["📦 Containers"]
      RegistryStore["🧱 Local Registry Store"]
      MySQL["🐬 MySQL"]
      MySQLExporter["🧠 MySQL Exporter"]
      NodeExporter["🗄️ Node Exporter"]
      Omada["🛜 Omada Controller"]
    end
  end

  %% =====================
  %% K3D CLUSTER
  %% =====================
  subgraph K3D["☸️ K3D Kubernetes Cluster"]

    %% --- Control Plane ---
    subgraph ControlPlane["🧠 Control Plane"]
      MKCert["📜 MKCert CA Store"]
      MinIO["🪣 MinIO S3 Bucket"]
      Rancher["🐮 Rancher"]
      ArgoCD["🐙 Argo CD"]
      LocalRegistry["🧩 Local Container Registry"]
    end

    %% --- Ingress Controllers ---
    subgraph Ingress["🚪 Ingress Controllers"]
      IngressA["🌐 Traefik (80 / 443)"]
    end

    %% --- Observability ---
    subgraph Observability["📊 Observability Stack"]
      Prometheus["📈 Prometheus"]
      Grafana["🌀 Grafana"]
      FluentBit["🕊️ Fluent Bit"]
      ElasticSearch["🔎 Elasticsearch"]
      Kibana["📊 Kibana"]
    end
    
    %% =====================
    %% WORKLOAD NODES
    %% =====================
    subgraph Workloads["📱 Workloads"]

      %% -------- FMTS --------
      subgraph NodeA["🧵 FMTS Node"]
        subgraph ServicesA["⚙️ Services (HPA)"]
          RedisA1["🧮 Redis Master"]
          RedisA2["🧮 Redis Sentinels"]
        end
        subgraph PodsA["📦 App Pods (HPA)"]
          AppA1["📱 FMTS"]
          AppA2["📱 FMTS"]
          AppA3["📱 FMTS"]
          AppA4["📱 FMTS"]
        end
      end

      %% -------- HRIS --------
      subgraph NodeB["🧵 HRIS Node"]
        subgraph ServicesB["⚙️ Services (HPA)"]
          RedisB1["🧮 Redis Master"]
          RedisB2["🧮 Redis Sentinels"]
        end
        subgraph PodsB["📦 App Pods (HPA)"]
          AppB1["📱 HRIS"]
          AppB2["📱 HRIS"]
          AppB3["📱 HRIS"]
          AppB4["📱 HRIS"]
        end
      end

      %% -------- DCMS --------
      subgraph NodeC["🧵 DCMS Node"]
        subgraph ServicesC["⚙️ Services (HPA)"]
          RedisC1["🧮 Redis Master"]
          RedisC2["🧮 Redis Sentinels"]
        end
        subgraph PodsC["📦 App Pods (HPA)"]
          AppC1["📱 DCMS"]
          AppC2["📱 DCMS"]
          AppC3["📱 DCMS"]
          AppC4["📱 DCMS"]
        end
      end

      %% -------- EDTR --------
      subgraph NodeD["🧵 EDTR Node"]
        subgraph JobsD["⏰ Jobs (HPA)"]
          JobD1["⚙️ PICTO Metrics Agent"]
          JobD2["⚙️ PGO Metrics Agent"]
          JobD3["⚙️ PPDO Metrics Agent"]
          JobD4["⚙️ PHRMDO Metrics Agent"]
          CronJobD["💾 Sync Worker"]
        end
        subgraph ServicesD["⚙️ Services (HPA)"]
          RedisD1["🧮 Redis Master"]
          RedisD2["🧮 Redis Sentinels"]
        end
        subgraph PodsD["📦 App Pods (HPA)"]
          AppD1["📱 EDTR"]
          AppD2["📱 EDTR"]
          AppD3["📱 EDTR"]
          AppD4["📱 EDTR"]
        end
      end
    end
  end

  %% =====================
  %% FLOWS
  %% =====================
  DockerEngine --> Containers
  DockerEngine --> DockerHub
  MySQL --> MySQLExporter
  Cloudflare --> Cloudflared
  Omada --> Cloudflared
  Cloudflared --> MKCert
  MKCert -->|TLS Cert| Ingress
  Ingress --> NodeA
  Ingress --> NodeB
  Ingress --> NodeC
  Ingress --> NodeD

  LocalRegistry --> RegistryStore
  GitHub --> ArgoCD
  
  PodsA -->|Cache| ServicesA
  PodsB -->|Cache| ServicesB
  PodsC -->|Cache| ServicesC
  PodsD -->|Cache| ServicesD

  JobsD -->|Read/Write| ServicesD

  NodeA --> Observability
  NodeB --> Observability

  Host --> Observability
  Prometheus -->|Metrics Monitor| Grafana
  FluentBit --> ElasticSearch -->|Logs Monitor| Kibana
```

---

## Architecture - Process

```mermaid
flowchart LR
  RegistryStore["🧱 Local Registry Store"]
  MySQL["🐬 MySQL"]
  NodeExporter["🗄️ Node Exporter"]
  MySQLExporter["🧠 MySQL Exporter"]
  Omada["🛜 Omada Controller"]
  Cloudflared["☁️ Cloudflared"]
  
  Rancher["🐮 Rancher"]
  ArgoCD["🐙 Argo CD"]
  
  LocalRegistry["🧩 Local Container Registry"]
  DockerHub["🐳 DockerHub Registry"]
  MKCert["📜 MKCert CA Store"]
  MinIO["🪣 MinIO"]
  RedisMaster["🧮 Redis Master"]
  RedisSentinel["🧮 Redis Sentinel"]

  Ingress["🌐 Ingress Controller"]
  Apps["📱 Application Pods"]

  Prometheus["📈 Prometheus"]
  Grafana["🌀 Grafana"]

  FluentBit["🕊️ Fluent Bit"]
  ElasticSearch["🔎 ElasticSearch"]
  Kibana["📊 Kibana"]

  %% Image flow
  RegistryStore -->|Image Store| LocalRegistry
  LocalRegistry -->|Image Pull| Apps
  DockerHub -->|Image Pull| Apps

  %% GitOps
  Rancher -->|Kubernetes IDE| Config
  ArgoCD -->|Deployment| GitHub

  %% Traffic
  Omada -->|Network Controller| Infra
  Ingress -->|HTTP / HTTPS| Apps
  Cloudflared -->|Resolve Public DNS| Ingress
  MKCert -->|TLS Cert| Ingress
  RedisMaster -->|Write| MySQL
  Apps -->|Cache / Sessions / Read| RedisMaster
  Apps -->|Cache / Sessions / Read| RedisSentinel
  Apps -->|Cache / Sessions / Read| RedisSentinel
  Apps -->|SQL Queries| MySQL
  Apps -->|File Storage| MinIO

  %% Metrics
  MySQL -->|Export| MySQLExporter
  MySQLExporter --> Prometheus
  NodeExporter --> Prometheus
  Prometheus -->|Metrics Monitor| Grafana

  %% Logs
  Apps --> FluentBit
  FluentBit --> ElasticSearch
  ElasticSearch -->|Logs Monitor| Kibana
```

---

## 🚀 Startup Guide

### Prerequisites
- Docker & Docker Compose installed  
- Kubectl installed  
- K3D installed
- Helm installed

**Install pre-requisites and host level packages/modules**
```bash
make host-setup
```
---

### Start Core Host Infrastructure

1️⃣ **Build and push all containers to local registry**
```bash
make docker-build
```
2️⃣ **Run docker container core-services (exclude k8s)**
```bash
make docker-run
```
3️⃣ **Build kubernetes (K3D) infrastructure**
```bash
make  deploy
```
---
🖥️ **Check container-registry images**
```bash
make registry
```
🌐 **Check container-registry images (via Registry Browser)**
### 🌐 ** Wildcard Domains**

| Environment | Wildcard | Example / Link |
|:-------------|:----------|:----------------|
| 🏢 **Production** | `*.picto-sdn.com` | [https://registry.picto-sdn.com](https://registry.picto-sdn.com) |
| 🧪 **Development** | `*.picto-sdn.dev` | [Registry Browser](https://registry.picto-sdn.dev) |
| 🧭 **Dynamic (No-IP)** | `*.<HOST_IP>.nip.io` | [NO IP](https://registry.picto-sdn.com) |
| 💻 **Local** | `*.locahost` | [https://registry.locahost](https://registry.locahost) |

❌ **Destroy all containers/volumes/build/cache/network/clusters (Use with CAUTION)**
```bash
make destroy
```
