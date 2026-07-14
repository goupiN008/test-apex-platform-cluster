# ADR-002: Compute Strategy

## Status

Accepted

## Context

The platform hosts <100 pods across 5-6 tenants with variable usage patterns (dev environments idle overnight, staging used during testing, prod steady). We need a compute strategy that right-sizes infrastructure dynamically, supports environment-specific constraints (Spot for non-prod), and keeps costs low at small scale.

## Decision

**Karpenter v1.0** with two NodePools (prod On-Demand, non-prod Spot-preferred)

## Alternatives Considered

| Strategy | Pros | Cons |
|----------|------|------|
| **Karpenter** (chosen) | Dynamic right-sizing; native Spot; fast provisioning (~60s); consolidation; per-workload instance selection | Requires managing Karpenter controller lifecycle; newer than MNG |
| **Managed Node Groups (MNG)** | Familiar ASG model; predictable; AWS-managed AMI updates | Static sizing leads to waste at <100 pods; slower scale-up (2-5 min); Spot requires separate ASG; no consolidation |
| **EKS Auto Mode** | Zero node management; built-in Karpenter | Cannot separate prod/non-prod NodePools with different purchase types; less control |

## Rationale

1. **Cost efficiency at small scale**: With <100 pods and variable tenant usage, Karpenter's consolidation (`WhenEmptyOrUnderutilized`) removes idle nodes that MNG would keep running. Estimated 20-30% savings vs static MNG.

2. **Spot for non-prod**: Karpenter natively supports Spot instances with automatic fallback to On-Demand. Non-prod NodePool saves 60-70% on compute while prod stays On-Demand for reliability.

3. **Right-sizing**: Karpenter selects the optimal instance type per scheduling cycle — a burst of 10 dev pods gets a single m6i.xlarge rather than spinning up multiple smaller nodes.

4. **Speed**: ~60 second node launch (vs 2-5 minutes for MNG ASG scaling) reduces developer wait time in dev/staging environments.

5. **Stable APIs**: Karpenter v1.0 reached GA with stable APIs (NodePool, EC2NodeClass), eliminating the migration risk of earlier beta versions.

## Consequences

**Positive:**
- Cluster cost scales linearly with actual workload demand
- Non-prod environments use Spot (60-70% savings)
- No pre-provisioned capacity sitting idle
- Fast node provisioning improves developer experience

**Negative:**
- Karpenter controller is a critical dependency (if it fails, no new nodes provision)
- Team must understand Karpenter's NodePool/EC2NodeClass configuration
- Spot interruptions in non-prod (mitigated by Karpenter's automatic replacement)

## Research Sources

- Karpenter v1.0 GA documentation
- AWS re:Invent sessions on Karpenter cost optimization
- Karpenter consolidation policy documentation
