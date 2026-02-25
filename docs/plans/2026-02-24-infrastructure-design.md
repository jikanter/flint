# Phase 27: Infrastructure & Production Readiness — Design

**Date**: 2026-02-24
**Status**: Approved
**Approach**: Terraform + Kustomize + GitHub Actions CD (Approach B)

## Decisions

| Aspect | Choice | Rationale |
|--------|--------|-----------|
| Cloud | AWS | Strongest Elixir ecosystem support, native S3, SES |
| Orchestration | EKS (Kubernetes) | Portable manifests, flexible scaling, future-proof |
| Scale target | Small community (50-500 concurrent) | Multi-AZ, autoscaling, but not multi-region |
| Mobile strategy | Capacitor shell → Flutter native over time | Ship fast, iterate native |
| TURN deployment | Dedicated node group | Isolate bandwidth-heavy media relay |
| SFU deployment | In-process (Phoenix) | Simpler at this scale, split later if needed |
| DNS | Subdomains under `flint.cx` | Clean separation, wildcard TLS |
| Observability | Prometheus + Grafana + Loki | Free, excellent BEAM/Phoenix telemetry |
| Secrets | AWS Secrets Manager | Native EKS integration, low maintenance |
| IaC | Terraform (HCL) | Industry standard, mature AWS provider |
| K8s manifests | Kustomize | Built into kubectl, no template language |
| CD | GitHub Actions | Extends existing CI, no extra cluster tooling |

## 1. AWS Infrastructure (Terraform)

### VPC & Networking

- VPC CIDR `10.0.0.0/16` across 3 AZs (e.g. `us-east-1a/b/c`)
- 3 public subnets: ALB, NAT gateway, TURN server NLB
- 3 private subnets: EKS worker nodes, RDS
- Single NAT Gateway (cost optimization; upgrade to per-AZ later)
- Security groups:
  - ALB → app pods: TCP 4000
  - App pods → RDS: TCP 5432
  - TURN: UDP 3478 + UDP 49152-65535 (relay range)

### EKS Cluster

- Kubernetes 1.31 (latest stable)
- Managed node group — **app**: `t3.medium` (2 vCPU / 4GB), min 2 / max 5, across 3 AZs
- Managed node group — **turn**: `c5.xlarge` (4 vCPU / 8GB), min 1 / max 3, bandwidth-optimized
- Cluster Autoscaler for both node groups
- AWS Load Balancer Controller for ALB Ingress
- EBS CSI driver for persistent volumes
- Secrets Store CSI driver for AWS Secrets Manager integration

### RDS PostgreSQL

- Engine: PostgreSQL 16
- Instance: `db.t4g.medium` (2 vCPU / 4GB, ARM burstable)
- Multi-AZ: yes (automatic failover)
- Storage: 20GB gp3, autoscaling to 100GB
- Automated backups: 7-day retention, daily snapshots
- Parameter group: `max_connections=200`

### S3

- `flint-uploads-{env}`: user file uploads (private, presigned URLs or CloudFront signed)
- `flint-assets-{env}`: Phoenix static assets (public-read, CloudFront CDN)
- Lifecycle: incomplete multipart uploads cleaned after 7 days

### CloudFront

- Uploads distribution: signed URLs, origin = uploads bucket
- Assets distribution: public, aggressive caching (1 year for digested assets)
- Custom domain: `cdn.flint.cx`

### Route53

- Hosted zone: `flint.cx`
- `app.flint.cx` → ALB
- `turn.flint.cx` → NLB (TURN server)
- `api.flint.cx` → ALB (same target, path-based routing later for mobile API)
- `cdn.flint.cx` → CloudFront

### ACM

- Wildcard certificate: `*.flint.cx` + `flint.cx` (DNS validation via Route53)

### ECR

- Repositories: `flint/app`, `flint/turn`
- Lifecycle: keep last 20 tagged images, expire untagged after 7 days

### SES

- Verified domain: `flint.cx`
- Swoosh adapter: `Swoosh.Adapters.AmazonSES`
- Sending address: `noreply@flint.cx`

### Secrets Manager

- `flint/{env}/database` — DATABASE_URL
- `flint/{env}/secret-key-base` — Phoenix SECRET_KEY_BASE
- `flint/{env}/turn` — TURN shared secret
- `flint/{env}/ses` — SES SMTP credentials

## 2. Kubernetes Workloads (Kustomize)

### Phoenix App

- Deployment: 2 replicas (HPA min 2, max 8, target 70% CPU)
- Image: from ECR `flint/app`
- Port: 4000
- Liveness probe: `GET /health/live` (BEAM process check)
- Readiness probe: `GET /health/ready` (DB + PubSub check)
- Resources: requests `256m CPU / 512Mi`, limits `1 CPU / 1Gi`
- Secrets: mounted from AWS Secrets Manager via CSI
- Erlang clustering: `libcluster` with Kubernetes DNS strategy
- Session affinity: sticky sessions on ALB (LiveView websockets)

### TURN Server (coturn)

- Deployment: 1 replica (HPA min 1, max 3, target 60% CPU)
- Image: from ECR `flint/turn` (thin wrapper on `coturn/coturn`)
- Node selector: `nodegroup: turn`
- Ports: 3478 TCP+UDP, 49152-65535 UDP (relay)
- Service type: LoadBalancer (NLB for UDP support)
- Config: time-limited credentials via shared secret
- Resources: requests `500m CPU / 512Mi`, limits `2 CPU / 2Gi`

### Ingress (ALB)

- AWS ALB Ingress Controller annotations
- Host-based routing: `app.flint.cx` and `api.flint.cx` → Phoenix service
- TLS termination at ALB (ACM wildcard cert)
- Idle timeout: 3600s (long-lived websockets)
- CORS: configured for Capacitor mobile shell origin

### Monitoring Stack

- kube-prometheus-stack (Helm exception — pragmatic for the monitoring stack)
- Prometheus scrapes Phoenix `/metrics` (via `prom_ex`):
  - BEAM VM: process count, memory, scheduler utilization, GC
  - Phoenix: request latency, websocket connections, LiveView mounts
  - Ecto: query time, pool checkout, queue length
  - Custom: voice participants, SFU peers, messages/sec
- Grafana: preloaded dashboards (Phoenix, BEAM, Postgres, voice/SFU, cluster)
  - Internal access at `grafana.flint.cx` (basic auth or VPN)
- Loki + Promtail: container log aggregation
- Alertmanager: email alerts (SES) for pod crash loops, RDS CPU > 80%, node disk pressure, cert expiry < 14 days

### Namespaces

- `flint-staging` — staging workloads
- `flint-production` — production workloads
- `monitoring` — Prometheus, Grafana, Loki
- `kube-system` — cluster add-ons

### Network Policies

- App pods: ingress from ALB only, egress to RDS + S3 + SES + TURN
- TURN pods: ingress from internet (UDP), egress to app pods (signaling)
- Monitoring: ingress from within cluster, egress to alerting endpoints

## 3. Docker

### Dockerfile.app (multi-stage)

1. **Build stage** (`hexpm/elixir:1.19-erlang-28-alpine`): install deps, compile, `mix assets.deploy`, `mix release`
2. **Runtime stage** (`alpine:3.20`): release binary only, libstdc++, openssl, ncurses
3. Target: ~50-80MB final image
4. Build args: `MIX_ENV=prod`, `SECRET_KEY_BASE`

### Dockerfile.turn

- Thin wrapper on `coturn/coturn:latest`
- Custom `turnserver.conf` template reading env vars at startup

### docker-compose.dev.yml

- Local dev parity: Phoenix app, PostgreSQL 16, coturn
- Optional — not required for development (existing .envrc + remote Postgres still works)

## 4. CI/CD Pipeline (GitHub Actions)

### ci.yml (enhanced)

- Existing: compile, format, unused deps, tests
- New: Docker build smoke test (build image, verify `/health/live` responds)

### deploy.yml (new)

1. Build Docker image → push to ECR (tagged `git-SHA` + `latest`)
2. Apply staging: `kubectl apply -k ops/k8s/overlays/staging` → wait for rollout → smoke test
3. Manual approval gate (GitHub Environment protection rule)
4. Apply production: `kubectl apply -k ops/k8s/overlays/production` → wait for rollout → verify health
5. Post deployment status notification

### release-mobile.yml (stub)

- Placeholder for Capacitor builds (iOS TestFlight, Android Play internal track)
- Triggered on `mobile-v*.*.*` tags

### Authentication

- GitHub OIDC → AWS IAM role (no long-lived keys)
- IAM role scoped to: ECR push, EKS kubectl, S3 asset upload
- Kubeconfig generated dynamically via `aws eks update-kubeconfig`

## 5. Application Changes

### Health Endpoints

- `GET /health/live` — 200 if BEAM is running
- `GET /health/ready` — 200 if DB pool and PubSub connected
- Simple Plug, no authentication

### prom_ex

- Add `prom_ex` to `mix.exs`
- Configure: Phoenix, Ecto, BEAM, LiveView dashboards
- Expose `GET /metrics` (Prometheus scrape target)

### S3 Upload Adapter

- Add `ex_aws` + `ex_aws_s3` to `mix.exs`
- Replace local file storage with S3
- Presigned URL generation for direct client uploads
- CloudFront URL rewriting for downloads

### libcluster

- Add `libcluster` to `mix.exs`
- Kubernetes DNS strategy for Erlang node discovery
- Required for cross-pod PubSub, Presence, SFU signaling

### Swoosh SES

- Switch prod adapter from `Swoosh.Adapters.Local` to `Swoosh.Adapters.AmazonSES`

### Runtime Config

- Add S3 bucket, CloudFront domain, libcluster config to `config/runtime.exs`

## 6. Directory Structure

```
ops/
├── terraform/
│   ├── main.tf
│   ├── variables.tf
│   ├── outputs.tf
│   ├── vpc.tf
│   ├── eks.tf
│   ├── rds.tf
│   ├── s3.tf
│   ├── cloudfront.tf
│   ├── route53.tf
│   ├── acm.tf
│   ├── ecr.tf
│   ├── ses.tf
│   ├── secrets.tf
│   ├── iam.tf
│   └── environments/
│       ├── staging.tfvars
│       └── production.tfvars
├── k8s/
│   ├── base/
│   │   ├── kustomization.yaml
│   │   ├── namespace.yaml
│   │   ├── app-deployment.yaml
│   │   ├── app-service.yaml
│   │   ├── app-hpa.yaml
│   │   ├── app-ingress.yaml
│   │   ├── turn-deployment.yaml
│   │   ├── turn-service.yaml
│   │   ├── turn-hpa.yaml
│   │   ├── turn-configmap.yaml
│   │   ├── secrets-provider.yaml
│   │   ├── network-policies.yaml
│   │   └── health-check-job.yaml
│   └── overlays/
│       ├── staging/
│       │   ├── kustomization.yaml
│       │   └── patches/
│       │       ├── app-replicas.yaml
│       │       └── turn-replicas.yaml
│       └── production/
│           ├── kustomization.yaml
│           └── patches/
│               ├── app-replicas.yaml
│               └── turn-replicas.yaml
├── docker/
│   ├── Dockerfile.app
│   ├── Dockerfile.turn
│   ├── .dockerignore
│   └── docker-compose.dev.yml
├── monitoring/
│   ├── kustomization.yaml
│   ├── prometheus-values.yaml
│   ├── grafana-dashboards/
│   │   ├── phoenix.json
│   │   ├── beam-vm.json
│   │   ├── postgres.json
│   │   └── voice-sfu.json
│   └── alertmanager-config.yaml
├── scripts/
│   ├── bootstrap.sh
│   ├── db-backup.sh
│   ├── db-restore.sh
│   ├── rollback.sh
│   └── port-forward.sh
└── README.md
```

## 7. Parallel Agent Team

Implementation will be executed by three parallel agents:

### DevOps Engineer
- Dockerfiles (app + turn)
- docker-compose.dev.yml
- GitHub Actions workflows (enhanced ci.yml, new deploy.yml, mobile stub)
- Operational scripts (bootstrap, backup, restore, rollback, port-forward)

### Systems Architect
- All Terraform files (VPC, EKS, RDS, S3, CloudFront, Route53, ACM, ECR, SES, Secrets Manager, IAM)
- Environment-specific tfvars
- Terraform state backend configuration

### Release Engineer
- All Kustomize manifests (base + overlays)
- Monitoring stack (Prometheus values, Grafana dashboards, Alertmanager config)
- Network policies
- Secrets provider class
- ops/README.md runbook
