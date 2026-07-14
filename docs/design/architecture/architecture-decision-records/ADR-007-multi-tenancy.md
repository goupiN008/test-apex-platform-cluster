# ADR-007: Multi-Tenancy Isolation Model

## Status

Accepted

## Context

5-6 tenant teams share a single EKS cluster across dev/staging/prod environments. We need an isolation model that prevents cross-tenant interference (noisy neighbor, security breach, resource exhaustion) while keeping operational overhead low enough for a small platform team.

## Decision

**Medium isolation**: Namespace boundaries + RBAC + NetworkPolicies + ResourceQuotas + Kyverno generate policies for automated enforcement

## Alternatives Considered

| Model | Isolation Level | Pros | Cons |
|-------|----------------|------|------|
| **Soft** (NS + RBAC only) | Low | Simple; fast onboarding | No network isolation; no resource limits; noisy neighbor risk |
| **Medium** (chosen) | Medium | Strong boundaries; automated enforcement; cost-efficient | Shared node blast radius; not suitable for untrusted tenants |
| **Hard** (dedicated node groups) | High | Workload isolation at node level; compliance-friendly | 5-6x node overhead; Karpenter NodePool per tenant; expensive |
| **Full** (separate clusters) | Maximum | Complete isolation; independent upgrades | 5-6x cluster cost; operational nightmare; defeated the purpose of shared platform |

## Rationale

1. **Right-sized for trust level**: 5-6 internal teams building a shared SaaS product implies mutual trust. They need isolation from accidental interference, not hostile attack. Medium isolation addresses this without the cost of hard boundaries.

2. **Kyverno automation**: The key insight is that medium isolation only works if policies are consistently enforced. Manual creation of NetworkPolicies, quotas, and RBAC per namespace is error-prone. Kyverno's `generate` capability ensures every namespace is born with correct isolation — the platform team never forgets a policy.

3. **Cost efficiency**: Hard isolation (node-per-tenant) would require minimum 1 node per tenant × 3 environments = 15-18 dedicated nodes. At m6i.large ($0.096/hr), that's ~$1,036/month minimum even when idle. Medium isolation allows workloads to share nodes, needing only 4-5 total nodes.

4. **NetworkPolicy enforcement**: Default-deny NetworkPolicies prevent the most common multi-tenant issue — accidental cross-namespace traffic. A bug in tenant-alpha's service cannot reach tenant-beta's pods.

5. **ResourceQuotas prevent noisy neighbor**: Without quotas, one tenant's memory-leaking pod could OOM-kill pods on a shared node. Per-namespace quotas cap total resource consumption, and LimitRange sets per-container defaults.

## Consequences

**Positive:**
- Strong isolation without dedicated infrastructure per tenant
- Automated policy enforcement reduces human error
- Cost-efficient: workloads share nodes, Karpenter optimizes placement
- Onboarding a new tenant = create a labeled namespace (everything else auto-generates)

**Negative:**
- Shared nodes mean a kernel exploit could cross tenant boundaries (acceptable for internal teams)
- ResourceQuota limits may need tuning as tenant workloads grow
- Kyverno becomes a cluster-critical dependency for isolation enforcement

## Research Sources

- EKS Best Practices Guide: Multi-tenancy
- Kyverno documentation: Generate rules and ClusterPolicy
- Kubernetes Multi-tenancy Working Group: Benchmarks
