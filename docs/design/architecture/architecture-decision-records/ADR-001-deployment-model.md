# ADR-001: EKS Deployment Model

## Status

Accepted

## Context

We need to choose an EKS deployment model for a multi-tenant SaaS platform hosting 20 stateless HTTP microservices. The platform serves 5-6 tenant teams with namespace-level isolation requirements, multi-environment support (dev/staging/prod), and Kyverno-based policy enforcement.

The deployment model determines the level of control over node management, networking configuration, and addon lifecycle.

## Decision

**Standard EKS** (self-managed data plane with Karpenter for compute)

## Alternatives Considered

| Model | Pros | Cons |
|-------|------|------|
| **Standard EKS** (chosen) | Full control over node config, networking, policies; supports all addons; Karpenter for dynamic compute | Higher operational overhead; team must manage upgrades |
| **EKS Auto Mode** | Minimal ops; AWS manages nodes, networking, storage; built-in Karpenter | Limited customization; cannot enforce tenant-specific NodePool constraints; newer service with less community tooling |
| **EKS with Fargate** | Zero node management; per-pod billing | No DaemonSets (breaks FluentBit, node-exporter); limited to 29 pods per node; no Spot pricing; higher per-pod cost at scale |

## Rationale

1. **Multi-tenant isolation requires NodePool control**: We need separate Karpenter NodePools for prod vs non-prod to enforce Spot-only for dev/staging while guaranteeing On-Demand for production. Auto Mode does not support this granularity.

2. **Policy engine compatibility**: Kyverno DaemonSet and admission webhook require standard nodes. Fargate does not support DaemonSets.

3. **Open-source observability**: FluentBit runs as a DaemonSet for log collection; node-exporter requires hostPath access. Both are incompatible with Fargate.

4. **Cost optimization**: Standard EKS + Karpenter enables Spot for non-prod, consolidation policies, and fine-grained instance type selection — the primary cost levers for this workload profile.

5. **Maturity**: Standard EKS is the most battle-tested model with the widest community support, Terraform module coverage, and troubleshooting documentation.

## Consequences

**Positive:**
- Full control over compute, networking, and security configuration
- All addon patterns (DaemonSets, hostPath, privileged pods for monitoring) are supported
- Karpenter provides rapid, cost-optimized node provisioning

**Negative:**
- Team must manage Kubernetes version upgrades (quarterly cadence)
- Team must maintain Karpenter, ArgoCD, and addon lifecycle
- Slightly higher operational burden vs Auto Mode

## Research Sources

- AWS EKS documentation: Deployment model comparison
- EKS Best Practices Guide: Choosing compute options
- Karpenter v1.0 GA announcement (August 2024)
