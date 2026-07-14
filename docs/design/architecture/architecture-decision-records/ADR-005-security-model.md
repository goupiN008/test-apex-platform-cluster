# ADR-005: Security Model

## Status

Accepted

## Context

A multi-tenant platform requires defense-in-depth security: workload identity (IAM), container security (pod restrictions), governance (policy enforcement), and secrets management. The platform hosts a public application with no formal compliance requirement, but good security hygiene is expected.

## Decision

**Pod Identity** for IAM + **PSA Restricted** for pod security + **Kyverno** for policy enforcement + **External Secrets Operator** for secrets management

## Alternatives Considered

### IAM Model

| Approach | Pros | Cons |
|----------|------|------|
| **Pod Identity** (chosen) | Simpler setup; session tags; role chaining; no OIDC provider management | Requires EKS 1.24+; newer (less community examples) |
| **IRSA** | Mature; wide support; works with Fargate | OIDC provider per cluster; more complex trust policies |

### Pod Security

| Approach | Pros | Cons |
|----------|------|------|
| **PSA Restricted** (chosen) | Built-in; no extra components; strictest baseline | Less flexible than policy engines for custom rules |
| **PSA Baseline** | Permissive; fewer pod failures | Allows risky configurations (host networking, etc.) |

### Policy Engine

| Approach | Pros | Cons |
|----------|------|------|
| **Kyverno** (chosen) | K8s-native YAML policies; generate/mutate/validate; simpler learning curve | Single-vendor; younger than OPA |
| **OPA Gatekeeper** | CNCF graduated; Rego is powerful | Rego learning curve; no generate/mutate; constraint templates complex |
| **Both** | Maximum coverage | Operational overhead of two engines; potential conflicts |

### Secrets

| Approach | Pros | Cons |
|----------|------|------|
| **ESO** (chosen) | Multi-provider; K8s-native; auto-sync; tenant isolation via SecretStore | Additional controller; sync delay |
| **Secrets Store CSI** | Mount as volume; no K8s Secret created | Less flexible; volume-mount only; harder RBAC |
| **Direct SDK** | No middleware | Every app needs SDK; no standardization |

## Rationale

1. **Pod Identity over IRSA**: Pod Identity is the recommended approach for new EKS clusters (1.24+). It simplifies IAM association (no OIDC provider), supports session tags for audit, and enables role chaining. Since we're greenfield, there's no legacy IRSA to maintain.

2. **PSA Restricted for tenants**: Multi-tenant isolation demands the strictest pod security. Restricted level prevents privilege escalation, host access, and root containers — the primary attack vectors in shared clusters. Platform namespaces use baseline where elevated access is necessary (node-exporter, Kyverno).

3. **Kyverno for multi-tenant governance**: Kyverno's `generate` capability is uniquely suited to automated tenant onboarding — creating ResourceQuotas, NetworkPolicies, and RoleBindings when a namespace appears. OPA/Gatekeeper can only validate/deny; it cannot create resources.

4. **ESO for tenant-scoped secrets**: ESO's `SecretStore` resource enables per-namespace secret access scoped to a Secrets Manager path prefix. This provides natural tenant isolation without complex IAM cross-cutting.

## Consequences

**Positive:**
- Defense-in-depth: four layers of security (identity, container, governance, secrets)
- Automated security posture via Kyverno (new namespaces are born secure)
- Tenant workloads cannot escalate to cluster-level access
- Secrets are never stored in Git; synced from Secrets Manager

**Negative:**
- PSA restricted may require tenant workload adjustments (no root, read-only rootfs)
- Kyverno is a cluster-critical component (if it fails, policy enforcement stops)
- ESO sync delay (up to 1 hour) means secret rotations aren't instant

## Research Sources

- EKS Pod Identity documentation
- Kubernetes Pod Security Standards: Restricted profile
- Kyverno documentation: Generate rules
- External Secrets Operator: AWS provider
