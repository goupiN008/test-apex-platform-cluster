# ADR-006: Observability Stack

## Status

Accepted

## Context

The platform requires metrics, logs, and alerting for both platform operators and tenant teams. The user explicitly requires an open-source stack (Prometheus, Grafana, Loki, FluentBit) with no vendor lock-in. Multi-tenant visibility is needed — each tenant should see only their own data.

## Decision

**Self-managed open-source stack**: Prometheus + Grafana v11.1 + Loki v3.1 + FluentBit v3.1

## Alternatives Considered

| Stack | Pros | Cons |
|-------|------|------|
| **Self-managed OSS** (chosen) | Full control; no vendor lock-in; rich ecosystem; cost-predictable (only infra cost) | Operational overhead; must manage upgrades, storage, scaling |
| **AWS-managed (AMP + AMG + CloudWatch)** | Zero maintenance; auto-scaling; native AWS integration | Higher cost at scale; vendor lock-in; less customization |
| **Hybrid (CloudWatch logs + Prometheus metrics)** | Best-of-both; managed logs with rich metrics | Split tooling; two places to look; CloudWatch Logs query limitations |
| **Third-party SaaS (Datadog, New Relic)** | Feature-rich; zero infra; AI-powered | Expensive per-host pricing; vendor lock-in; data egress costs |

## Rationale

1. **User requirement**: The user explicitly requested Prometheus, Grafana, Loki, and FluentBit. This is the primary driver.

2. **Multi-tenant isolation**: Grafana organizations or folder RBAC enables per-tenant dashboards. Loki's label-based access control restricts log queries by namespace. Prometheus recording rules can pre-aggregate per-tenant metrics.

3. **Cost predictability**: Self-managed OSS costs only infrastructure (EBS for Prometheus TSDB, S3 for Loki chunks). No per-metric or per-GB ingestion charges that grow unpredictably with tenant count.

4. **Scale-appropriate**: At <100 pods and 5-6 tenants, the operational burden is manageable. A single Prometheus instance with 15-day retention handles the metrics volume. Loki in simple-scalable mode handles the log volume.

5. **Community ecosystem**: Thousands of pre-built Grafana dashboards, Prometheus exporters, and alerting rules available. kube-prometheus-stack provides a production-ready starting point.

## Consequences

**Positive:**
- Full control over data retention, access, and processing
- No ongoing license costs — only infrastructure
- Rich ecosystem of dashboards and alerting rules
- Tenant-isolated observability without complex configuration

**Negative:**
- Platform team must manage upgrades (Prometheus, Grafana, Loki — separate lifecycles)
- Storage management: Prometheus TSDB grows with cardinality; Loki chunks need S3 lifecycle policies
- No built-in AI/ML anomaly detection (vs. Datadog or CloudWatch Anomaly Detection)
- If cluster goes down, monitoring goes down with it (mitigated by CloudWatch for EKS audit logs)

## Research Sources

- Grafana Loki v3.1 documentation: Simple-scalable deployment
- kube-prometheus-stack Helm chart documentation
- FluentBit Kubernetes filter documentation
- Grafana RBAC: Organization and folder-level access control
