# System Architecture: platform-cluster

## 1. Executive Summary

**platform-cluster** is a multi-tenant Amazon EKS platform serving 5-6 development teams through a shared cluster with namespace-level isolation. The platform hosts 20 stateless HTTP microservices across dev, staging, and production environments within a single cluster in us-east-1.

The architecture prioritizes tenant isolation through Kyverno-enforced policies, cost efficiency through Karpenter dynamic node management, and operational visibility through a self-managed open-source observability stack (Prometheus, Grafana, Loki, FluentBit).

### Key Design Principles

- **Shared infrastructure, isolated tenants** — One cluster reduces operational overhead; namespace boundaries enforce security
- **Automation-first onboarding** — Kyverno generate policies eliminate manual provisioning for new tenants
- **Open-source observability** — No vendor lock-in; full control over metrics, logs, and dashboards
- **GitOps-driven delivery** — ArgoCD manages all in-cluster workloads; Terraform manages AWS infrastructure
- **Cost-conscious at small scale** — Karpenter right-sizes nodes for <100 pods without over-provisioning

### Requirements Recap

| Requirement | Architectural Solution |
|------------|----------------------|
| Multi-tenant (5-6 teams) | Namespace isolation + RBAC + NetworkPolicy + ResourceQuota |
| Multi-env single cluster | Environment labels + per-env NodePools + namespace naming convention |
| Open-source observability | Prometheus + Grafana + Loki + FluentBit |
| Automated onboarding | Kyverno ClusterPolicy with generate rules |
| HTTP microservices | ALB Ingress via AWS Load Balancer Controller |
| Stateless workloads | No PV requirements; recovery from Git |
| 99.9% availability | Multi-AZ spread + PDBs + health probes |
| Cost efficiency | Karpenter consolidation + Spot for non-prod |

---

## 2. Cluster Architecture Overview

### 2.1 Cluster Topology

The cluster runs Standard EKS 1.30 with Karpenter managing compute. The control plane is AWS-managed across three availability zones. Worker nodes are provisioned dynamically by Karpenter based on pending pod requests.

```mermaid
graph TB
    subgraph "AWS Cloud — us-east-1"
        subgraph "EKS Control Plane (AWS-managed)"
            API[API Server]
            ETCD[etcd]
            SCHED[Scheduler]
            CCM[Cloud Controller]
        end

        subgraph "Existing VPC"
            subgraph "Public Subnets (2+ AZs)"
                ALB[Application Load Balancer]
            end

            subgraph "Private Subnets (2+ AZs)"
                subgraph "Worker Nodes (Karpenter-managed)"
                    NG1[m6i.large — Prod NodePool]
                    NG2[m6i.large — NonProd NodePool]
                end

                subgraph "Platform Namespace"
                    ARGO[ArgoCD]
                    KYV[Kyverno]
                    PROM[Prometheus]
                    GRAF[Grafana]
                    LOKI[Loki]
                    FB[FluentBit DaemonSet]
                    ESO[External Secrets Operator]
                    LBC[AWS LB Controller]
                    KARP[Karpenter Controller]
                end

                subgraph "Tenant Namespaces"
                    T1P[tenant-alpha-prod]
                    T1S[tenant-alpha-staging]
                    T1D[tenant-alpha-dev]
                    T2P[tenant-beta-prod]
                    TN[... more tenants]
                end
            end
        end

        ECR[Amazon ECR]
        SM[Secrets Manager]
        CW[CloudWatch Logs]
        S3[S3 — Loki Storage]
    end

    ALB --> T1P
    ALB --> T2P
    API --> NG1
    API --> NG2
    KARP --> NG1
    KARP --> NG2
    ESO --> SM
    FB --> LOKI
    LOKI --> S3
    ARGO --> T1P
    ARGO --> T1S
```

### 2.2 VPC and Network Layout

The cluster deploys into an existing VPC. The architecture requires public subnets for ALB placement and private subnets for worker nodes. All pod-to-pod traffic stays within private subnets.

```mermaid
graph TB
    subgraph "VPC (Existing)"
        subgraph "AZ-a"
            PUBa[Public Subnet — ALB]
            PRIVa[Private Subnet — Nodes/Pods]
        end
        subgraph "AZ-b"
            PUBb[Public Subnet — ALB]
            PRIVb[Private Subnet — Nodes/Pods]
        end

        IGW[Internet Gateway]
        NAT[NAT Gateway]
    end

    Internet((Internet)) --> IGW --> PUBa
    Internet --> IGW --> PUBb
    PRIVa --> NAT --> IGW
    PRIVb --> NAT --> IGW

    PUBa -.->|ALB targets| PRIVa
    PUBb -.->|ALB targets| PRIVb
```

### 2.3 Addon Architecture and Dependencies

Platform addons have explicit dependency ordering. Karpenter must be operational before workload pods can schedule. Kyverno must be active before tenant namespaces are created to ensure policies generate correctly.

```mermaid
graph LR
    subgraph "Layer 1: Infrastructure (Terraform)"
        VPC[VPC/Subnets]
        EKS[EKS Cluster]
        IAM[IAM Roles]
    end

    subgraph "Layer 2: Platform Core (ArgoCD)"
        KARP[Karpenter]
        LBC[AWS LB Controller]
        KYV[Kyverno]
        ESO[External Secrets Operator]
    end

    subgraph "Layer 3: Observability (ArgoCD)"
        PROM[Prometheus + Alertmanager]
        GRAF[Grafana]
        LOKI[Loki]
        FB[FluentBit]
    end

    subgraph "Layer 4: Tenant Workloads (ArgoCD)"
        APPS[Tenant Applications]
    end

    VPC --> EKS --> IAM
    IAM --> KARP
    IAM --> LBC
    EKS --> KYV
    EKS --> ESO
    KARP --> PROM
    KYV --> APPS
    ESO --> APPS
    PROM --> GRAF
    FB --> LOKI
```

---

## 3. Compute Architecture

### 3.1 Strategy: Karpenter v1.0

Karpenter dynamically provisions nodes based on pending pod requirements. For a cluster with <100 pods across 5-6 tenants, this avoids the cost of pre-provisioned node groups that sit underutilized during off-peak hours.

Two NodePools separate production workloads (On-Demand, prioritized) from non-production (Spot-eligible, cost-optimized):

| NodePool | Environment | Instance Types | Purchase | Consolidation |
|----------|------------|----------------|----------|---------------|
| prod | Production namespaces | m6i.large, m6i.xlarge, c6i.large | On-Demand | WhenEmpty |
| non-prod | Dev + Staging namespaces | m6i.large, m5.large, c6i.large | Spot preferred, On-Demand fallback | WhenEmptyOrUnderutilized |

### 3.2 Node Configuration

- **AMI**: Bottlerocket (preferred) or AL2023 — AL2 is deprecated for new clusters
- **Architecture**: x86_64 only (amd64)
- **OS**: Bottlerocket provides minimal attack surface, automatic updates, and immutable rootfs
- **Topology**: Nodes spread across 2+ AZs via Karpenter's topology spread

### 3.3 Scaling Behavior

With 20 microservices at <100 pods, the cluster will typically run 3-5 nodes:
- **Scale-up**: Karpenter detects pending pods, provisions right-sized node within 60-90 seconds
- **Scale-down**: Consolidation removes underutilized nodes after grace period (5 minutes non-prod, 30 minutes prod)
- **Disruption budgets**: Karpenter respects PDBs during consolidation — no tenant disruption

---

## 4. Networking Architecture

### 4.1 VPC CNI — Secondary IP Mode

Each pod receives a real VPC IP address from the node's ENI secondary IPs. At <100 pods on m6i.large instances (max 29 pods/node via ENI limits), Secondary IP mode provides ample capacity without the complexity of Prefix Delegation.

| Factor | Value |
|--------|-------|
| CNI mode | Secondary IP (default) |
| Max pods/node (m6i.large) | 29 |
| Estimated nodes needed | 4-5 (for 100 pods) |
| IP consumption | ~105 IPs (nodes + pods) |

### 4.2 Ingress — ALB via AWS Load Balancer Controller v2.8

HTTP workloads route through Application Load Balancers managed by the AWS Load Balancer Controller. Each environment gets its own ALB to isolate blast radius:

| ALB | Scope | Features |
|-----|-------|----------|
| prod-alb | Production tenant services | WAF integration, access logs, SSL termination |
| non-prod-alb | Dev + Staging services | Basic routing, lower timeout settings |

Routing strategy:
- **Host-based routing**: `<tenant>.<env>.platform.example.com` → tenant namespace service
- **Path-based routing**: Available for services exposing multiple paths
- **SSL termination**: At ALB level with ACM certificates

### 4.3 DNS and Service Discovery

- **Internal**: CoreDNS (EKS-managed addon) for cluster-internal service discovery
- **External**: Route 53 for public DNS → ALB mapping
- **Cross-namespace**: Allowed only via explicit NetworkPolicy rules

### 4.4 Network Policies

Default-deny posture per tenant namespace. Kyverno generates NetworkPolicies automatically on namespace creation:

- **Deny all ingress/egress by default** — tenants must explicitly allow
- **Allow DNS** — egress to kube-dns on port 53
- **Allow intra-namespace** — pods within same namespace can communicate
- **Allow from ALB** — ingress from AWS LB Controller namespace
- **Block cross-tenant** — no direct pod-to-pod across tenant namespaces

---

## 5. Multi-Tenancy Architecture

### 5.1 Isolation Model: Medium

The medium isolation model provides strong boundaries without the cost overhead of dedicated node groups per tenant. It combines four layers of isolation:

```mermaid
graph TB
    subgraph "Isolation Layers"
        L1[Layer 1: Namespace Boundary]
        L2[Layer 2: RBAC — Role-Based Access Control]
        L3[Layer 3: Network Policies — Traffic Isolation]
        L4[Layer 4: Resource Quotas — Blast Radius Limits]
        L5[Layer 5: Kyverno Policies — Governance Enforcement]
    end
    L1 --> L2 --> L3 --> L4 --> L5
```

### 5.2 Namespace Structure

```
platform-system/              # ArgoCD, Kyverno, monitoring, ESO, LBC, Karpenter
monitoring/                   # Prometheus, Grafana, Loki, Alertmanager
tenant-alpha-prod/            # Tenant Alpha — production
tenant-alpha-staging/         # Tenant Alpha — staging
tenant-alpha-dev/             # Tenant Alpha — development
tenant-beta-prod/             # Tenant Beta — production
tenant-beta-staging/          # Tenant Beta — staging
tenant-beta-dev/              # Tenant Beta — development
... (5-6 tenants × 3 envs = 15-18 tenant namespaces)
```

### 5.3 Automated Onboarding via Kyverno

When a namespace with label `tenant.platform/name: <tenant>` is created, Kyverno ClusterPolicies automatically generate:

| Generated Resource | Purpose |
|-------------------|---------|
| ResourceQuota | CPU/memory limits per environment tier |
| LimitRange | Default container requests/limits |
| NetworkPolicy (deny-all) | Default-deny ingress and egress |
| NetworkPolicy (allow-dns) | Permit DNS resolution |
| NetworkPolicy (allow-intra-ns) | Permit same-namespace communication |
| RoleBinding | Bind tenant team to namespace-scoped role |
| ServiceAccount | Default SA with Pod Identity association |

### 5.4 RBAC Model

| Principal | Scope | Role | Permissions |
|-----------|-------|------|-------------|
| Platform team | Cluster-wide | cluster-admin | Full access |
| Tenant team | Own namespaces (3 envs) | edit | Create/modify workloads, no cluster resources |
| CI/CD SA | Specific namespace | deploy (custom) | Update deployments, secrets, configmaps |
| Read-only auditor | All namespaces | view | Read-only for compliance reporting |

### 5.5 Resource Quotas by Environment Tier

| Environment | CPU Request | CPU Limit | Memory Request | Memory Limit | Pods |
|-------------|-------------|-----------|----------------|--------------|------|
| Production | 4 cores | 8 cores | 8Gi | 16Gi | 30 |
| Staging | 2 cores | 4 cores | 4Gi | 8Gi | 20 |
| Development | 1 core | 2 cores | 2Gi | 4Gi | 15 |

### 5.6 Cost Attribution

Per-tenant costs are tracked through resource quotas and Prometheus metrics:
- `kube_resourcequota` metrics per namespace → Grafana dashboard
- Label-based cost breakdown: `tenant`, `environment`, `service`
- Monthly cost reports generated from Prometheus time-series data

---

## 6. Security Architecture

### 6.1 IAM — Pod Identity

Pod Identity is the modern approach for EKS workload IAM (EKS 1.24+). Each platform component and tenant workload gets a dedicated IAM role with least-privilege permissions:

| Workload | IAM Role | Permissions |
|----------|----------|-------------|
| Karpenter | karpenter-controller | EC2 instance lifecycle, pricing API |
| AWS LB Controller | aws-lb-controller | ELBv2, EC2 security groups, WAF |
| External Secrets Operator | eso-controller | Secrets Manager read (scoped by path prefix) |
| ArgoCD | argocd-controller | ECR read, S3 read (for Helm charts) |
| FluentBit | fluentbit | CloudWatch Logs write (audit logs only) |
| Velero | velero-backup | S3 read/write (backup bucket) |
| Tenant workloads | tenant-<name>-<env> | Scoped per tenant (e.g., S3 bucket, SQS queue) |

### 6.2 Pod Security — PSA Restricted

Pod Security Admission enforces security baselines at the namespace level:

| Namespace Category | PSA Level | Effect |
|-------------------|-----------|--------|
| Tenant namespaces (all envs) | restricted | No root, no host networking, read-only rootfs, drop all capabilities |
| platform-system | baseline | Allows elevated for ArgoCD, Kyverno (they need host access for some operations) |
| monitoring | baseline | Prometheus node-exporter needs host access for metrics |

### 6.3 Policy Engine — Kyverno v1.12

Kyverno enforces governance policies cluster-wide:

**Enforce policies (block violations):**
- Block `latest` image tag
- Require resource requests and limits on all containers
- Block privileged containers and host PID/network
- Require approved container registries (ECR only)
- Block NodePort services (ALB ingress only)

**Generate policies (auto-create resources):**
- ResourceQuota on namespace creation
- LimitRange on namespace creation  
- NetworkPolicy (deny-all + allow-dns + allow-intra-ns) on namespace creation
- RoleBinding on namespace creation

**Mutate policies (inject defaults):**
- Add tenant/environment labels to all pods
- Inject resource requests if missing (from LimitRange defaults)

### 6.4 Secrets Management — External Secrets Operator v0.9

ESO syncs secrets from AWS Secrets Manager into Kubernetes Secrets:

- **SecretStore per tenant namespace** — scoped to path prefix `/platform-cluster/<tenant>/<env>/`
- **Refresh interval**: 1 hour (balance API cost vs freshness)
- **No cross-tenant access** — IAM policy on ESO restricts each SecretStore to its own path prefix
- **Rotation**: Secrets Manager handles rotation; ESO picks up new values on next sync

### 6.5 Encryption

| Layer | Mechanism |
|-------|-----------|
| etcd at rest | AWS-managed KMS (default EKS encryption) |
| EBS volumes | AWS-managed KMS (gp3 default encryption) |
| In-transit (pod-to-pod) | Not required (public application, no sensitive inter-service data) |
| In-transit (external) | TLS at ALB (ACM certificate) |
| Secrets at rest | Secrets Manager encryption (AWS-managed) |

### 6.6 Audit and Compliance

Simple compliance guidance (no formal framework required):
- **EKS audit logs**: Enabled, shipped to CloudWatch Logs for 90-day retention
- **GuardDuty EKS Runtime Monitoring**: Enabled for anomaly detection
- **ECR image scanning**: On-push scanning for vulnerabilities
- **Kyverno policy reports**: Aggregated for governance visibility

---

## 7. Addon Management — ArgoCD + Terraform (Pattern 2a)

### 7.1 Responsibility Split

| Layer | Managed By | What |
|-------|-----------|------|
| AWS Infrastructure | Terraform | VPC, EKS cluster, IAM roles, ECR, S3, Secrets Manager |
| Platform Addons | ArgoCD | Karpenter, Kyverno, ESO, LBC, observability stack |
| Tenant Workloads | ArgoCD | Application deployments per namespace |

### 7.2 ArgoCD Architecture

ArgoCD v2.11 runs in `platform-system` namespace with:

- **ApplicationSet per tenant** — generates ArgoCD Application for each tenant × environment combination
- **App-of-apps pattern** — one root Application manages all platform addons
- **RBAC**: Tenant teams see only their own Applications in the ArgoCD UI
- **SSO**: Integrated with corporate identity provider (if available)
- **Sync waves**: Ensure dependency ordering (Kyverno before tenant namespaces, ESO before tenant secrets)

### 7.3 Addon Versions (Pinned)

| Addon | Version | Source |
|-------|---------|--------|
| Karpenter | v1.0.0 | Helm chart from public ECR |
| ArgoCD | v2.11.5 | Helm chart |
| Kyverno | v1.12.4 | Helm chart |
| External Secrets Operator | v0.9.20 | Helm chart |
| AWS Load Balancer Controller | v2.8.1 | Helm chart |
| Prometheus (kube-prometheus-stack) | v61.x | Helm chart |
| Grafana | v11.1.0 | Included in kube-prometheus-stack |
| Loki | v3.1.0 | Helm chart (simple-scalable mode) |
| FluentBit | v3.1.4 | Helm chart (DaemonSet) |
| Velero | v1.16.2 | Helm chart |

---

## 8. Observability Architecture

### 8.1 Stack Overview

A fully self-managed open-source observability stack provides metrics, logs, and alerting without vendor lock-in:

```mermaid
graph LR
    subgraph "Collection"
        FB[FluentBit DaemonSet] -->|logs| LOKI[Loki]
        PROM[Prometheus] -->|scrape| PODS[Tenant Pods]
        PROM -->|scrape| NODES[Node Exporter]
        PROM -->|scrape| KSM[kube-state-metrics]
    end

    subgraph "Storage"
        LOKI -->|chunks| S3[S3 Bucket]
        PROM -->|TSDB| LOCAL[Local PV — 15d retention]
    end

    subgraph "Visualization & Alerting"
        GRAF[Grafana] -->|query| PROM
        GRAF -->|query| LOKI
        AM[Alertmanager] -->|routes| SLACK[Slack/PagerDuty per tenant]
    end
```

### 8.2 Metrics — Prometheus

- **Deployment**: kube-prometheus-stack Helm chart (includes Prometheus, Alertmanager, Grafana, node-exporter, kube-state-metrics)
- **Retention**: 15 days local TSDB (sufficient for <100 pods)
- **Tenant isolation**: ServiceMonitor per namespace; Grafana RBAC restricts tenant dashboards to their own data
- **Key metrics**: Pod resource usage, HTTP request rates, error rates, latency percentiles

### 8.3 Logs — Loki + FluentBit

- **FluentBit**: DaemonSet collecting container logs, enriching with namespace/pod/tenant labels
- **Loki**: Simple-scalable deployment mode (sufficient for this scale), S3 backend for chunk storage
- **Tenant isolation**: Loki label-based access control — tenants query only their own namespace logs
- **Retention**: 30 days in S3 (configurable per tier)

### 8.4 Alerting

- **Alertmanager**: Routes alerts per tenant to their preferred channel (Slack, PagerDuty, email)
- **Platform alerts**: Node health, addon health, resource exhaustion → platform team
- **Tenant alerts**: Pod restarts, high error rates, resource quota approaching → tenant team

### 8.5 Dashboards

Pre-built Grafana dashboards:
- **Platform overview**: Cluster health, node utilization, addon status
- **Per-tenant**: Resource usage, request rates, error budgets (one folder per tenant)
- **Cost**: Namespace-level resource consumption → cost attribution

---

## 9. Upgrade Strategy

### 9.1 In-Place Upgrade Process

In-place upgrades minimize cost (no parallel cluster) and are appropriate for <100 pods with PDB protection:

| Step | Action | Risk Mitigation |
|------|--------|-----------------|
| 1 | Upgrade control plane (EKS managed) | Zero-downtime; API server rolls automatically |
| 2 | Update Karpenter to version compatible with new K8s | Test in non-prod namespace first |
| 3 | Update addons (LBC, Kyverno, ESO) | ArgoCD sync with manual approval gate |
| 4 | Drift nodes to new AMI | Karpenter `Drift` detection auto-replaces nodes |
| 5 | Validate | Run smoke tests per namespace |

### 9.2 Disruption Management

- **PodDisruptionBudgets**: Every tenant deployment has `minAvailable: 1` (for replicas >= 2) or `maxUnavailable: 1`
- **Karpenter respects PDBs**: Node drain waits for PDB allowance before evicting
- **Maintenance window**: Non-prod upgrades during business hours; prod during low-traffic window

### 9.3 Version Support Policy

- Target: Always within N-1 of latest EKS version (stay in standard support)
- Upgrade cadence: Quarterly (every EKS minor release)
- Current: EKS 1.30 (latest standard support as of mid-2024)

---

## 10. Cost Optimization

### 10.1 Strategies

| Strategy | Estimated Savings | Applied To |
|----------|------------------|------------|
| Spot instances for non-prod | 60-70% on dev/staging nodes | Non-prod NodePool |
| Karpenter consolidation | 20-30% on underutilized nodes | Both NodePools |
| Right-sized instances | 10-20% vs over-provisioned | Instance selection |
| gp3 volumes (default) | 20% vs gp2 | All EBS volumes |

### 10.2 Cost Visibility

- Prometheus `kube_resourcequota` and `container_cpu_usage_seconds_total` per namespace
- Grafana cost dashboard: monthly estimated cost per tenant based on actual usage
- Resource quotas prevent runaway costs per namespace

### 10.3 Cost Governance

- LimitRange defaults prevent pods from requesting excessive resources
- ResourceQuotas cap total namespace consumption
- Karpenter `limits` on NodePools cap maximum cluster spend

---

## 11. Disaster Recovery and Backup

### 11.1 Strategy: Backup/Restore + GitOps

Stateless workloads mean the primary recovery mechanism is re-deploying from Git. Velero provides insurance for cluster state (CRDs, ConfigMaps, RBAC bindings) that isn't in Git.

| Component | Recovery Method | RPO | RTO |
|-----------|----------------|-----|-----|
| Workload deployments | ArgoCD re-sync from Git | 0 (Git is source of truth) | <15 min |
| Platform addons | ArgoCD re-sync | 0 | <30 min |
| AWS infrastructure | Terraform re-apply | 0 (state in S3) | <1 hour |
| Cluster state (CRDs, secrets, quotas) | Velero restore from S3 | 24 hours | <30 min |
| External data (RDS, S3) | AWS-managed backups | Per service SLA | Per service |

### 11.2 Velero Configuration

- **Schedule**: Daily backups at 02:00 UTC
- **Retention**: 7 days (non-production tier — stateless workloads)
- **Storage**: S3 bucket with lifecycle policy
- **Scope**: All namespaces except kube-system (EKS-managed)

### 11.3 Availability Design

- **Multi-AZ**: Nodes spread across 2+ AZs (Karpenter topology spread)
- **Pod topology**: `topologySpreadConstraints` with `maxSkew: 1` across zones
- **No single points of failure**: Platform addons run with 2+ replicas (ArgoCD, Prometheus)
- **Target**: 99.9% availability (43.8 minutes/month downtime budget)

---

## 12. Integration Points

### 12.1 External System Interfaces

| System | Protocol | Direction | Auth |
|--------|----------|-----------|------|
| Amazon ECR | HTTPS | Pull images | Pod Identity |
| AWS Secrets Manager | HTTPS | Read secrets | Pod Identity (ESO) |
| S3 (Loki chunks) | HTTPS | Read/Write | Pod Identity |
| S3 (Velero backups) | HTTPS | Read/Write | Pod Identity |
| S3 (Terraform state) | HTTPS | Read/Write | IAM role |
| CloudWatch Logs (audit) | HTTPS | Write | EKS control plane |
| Route 53 | HTTPS | DNS management | Terraform IAM |
| ACM | HTTPS | Certificate issuance | Terraform IAM |

### 12.2 Data Flow — Request Path

```mermaid
sequenceDiagram
    participant User
    participant Route53
    participant ALB
    participant Pod
    participant Service

    User->>Route53: DNS lookup (tenant.platform.example.com)
    Route53-->>User: ALB IP
    User->>ALB: HTTPS request
    ALB->>Pod: HTTP (target group routing)
    Pod->>Service: Internal service call (if needed)
    Service-->>Pod: Response
    Pod-->>ALB: HTTP response
    ALB-->>User: HTTPS response
```

---

## 13. Summary of Technology Decisions

| Component | Choice | Version | ADR |
|-----------|--------|---------|-----|
| Orchestration | Amazon EKS (Standard) | 1.30 | ADR-001 |
| Compute | Karpenter | v1.0.0 | ADR-002 |
| Networking | VPC CNI + ALB | v2.8.1 (LBC) | ADR-003 |
| GitOps | ArgoCD + Terraform | v2.11.5 | ADR-004 |
| Security | Pod Identity + PSA + Kyverno + ESO | Multiple | ADR-005 |
| Observability | Prometheus + Grafana + Loki + FluentBit | Multiple | ADR-006 |
| Multi-tenancy | Namespace isolation + Kyverno generate | v1.12.4 | ADR-007 |
| Backup | Velero | v1.16.2 | ADR-008 |
