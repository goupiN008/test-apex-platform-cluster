# ADR-008: Backup and Disaster Recovery Strategy

## Status

Accepted

## Context

The platform hosts stateless HTTP microservices with a 99.9% availability target. All workload definitions live in Git (ArgoCD-managed), and persistent application data resides in external AWS services (RDS, S3, etc. — outside cluster scope). We need a DR strategy that enables recovery from cluster-level failures without over-investing in infrastructure for stateless workloads.

## Decision

**Backup/restore** using Velero v1.16 + GitOps recovery (ArgoCD re-sync)

## Alternatives Considered

| Strategy | Pros | Cons |
|----------|------|------|
| **Backup/restore** (chosen) | Low cost; simple; appropriate for stateless workloads; GitOps provides fast recovery | RPO up to 24h for cluster state; RTO of ~1 hour for full rebuild |
| **Pilot light (warm standby)** | Faster failover; infra pre-provisioned | 2x infrastructure cost for standby cluster; complex DNS failover |
| **Active-active multi-region** | Near-zero downtime; best availability | Massive cost overhead; complex data synchronization; overkill for single-region SaaS |
| **GitOps-only (no Velero)** | Simplest; zero backup infrastructure | Loses CRDs, operator state, manually-created resources not in Git |

## Rationale

1. **Stateless workloads = fast recovery from Git**: Since all 20 microservices are stateless and defined in Git, the primary recovery mechanism is `terraform apply` (rebuild cluster) + ArgoCD sync (redeploy everything). This takes <1 hour.

2. **Velero as insurance**: While GitOps recovers most state, some resources aren't in Git — CRDs from operators, dynamically-generated secrets from ESO, Kyverno-generated resources, and any manual ConfigMaps. Velero's daily backup captures these.

3. **Cost appropriate**: A warm standby cluster ($500+/month for idle infrastructure) is not justified when RTO of <1 hour meets the 99.9% SLA (43.8 minutes/month budget). The probability of needing a full cluster rebuild is very low.

4. **99.9% achieved through design, not DR**: Availability comes from multi-AZ spread, PDBs, health probes, and Karpenter auto-replacement — not from a standby cluster. DR covers catastrophic failure (region outage, cluster corruption), not routine disruptions.

## Consequences

**Positive:**
- Minimal cost: one S3 bucket for Velero + existing GitOps infrastructure
- Simple to operate: daily cron backup, restore is a single Velero command
- GitOps ensures idempotent recovery (same state every time)
- Aligns with stateless workload profile

**Negative:**
- RPO of 24 hours for cluster state (CRDs, non-Git resources)
- RTO of ~1 hour for full cluster rebuild (Terraform + ArgoCD sync)
- Single-region: a full us-east-1 outage has no automatic failover (acceptable per requirements)
- Team must periodically test restore procedures (quarterly DR drill recommended)

## Research Sources

- Velero v1.16 documentation: AWS plugin
- EKS Best Practices Guide: Disaster Recovery
- ArgoCD documentation: Disaster recovery and cluster recreation
