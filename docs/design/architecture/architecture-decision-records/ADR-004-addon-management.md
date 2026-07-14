# ADR-004: Addon Management — ArgoCD + Terraform

## Status

Accepted

## Context

The platform needs a strategy for managing both AWS infrastructure (VPC, EKS, IAM) and in-cluster resources (addons, tenant workloads, policies). No existing CI/CD or GitOps tooling exists — starting from scratch.

## Decision

**Pattern 2a: ArgoCD + Terraform** (Terraform for AWS infra, ArgoCD for in-cluster resources)

## Alternatives Considered

| Pattern | Pros | Cons |
|---------|------|------|
| **Pattern 1: Terraform only** | Single tool; simple pipeline; familiar | Poor day-2 drift detection; slow apply cycles for app changes; no continuous reconciliation |
| **Pattern 2a: ArgoCD + Terraform** (chosen) | Clear separation; GitOps for apps; continuous reconciliation; drift detection | Two tools to learn; bridge between Terraform and ArgoCD outputs |
| **Pattern 2b: ArgoCD + ACK** (fully K8s-native) | Everything in K8s; single control plane | ACK maturity varies by service; complex debugging; less Terraform ecosystem |

## Rationale

1. **Clean responsibility boundary**: Terraform manages what it's best at (AWS APIs — VPC, EKS, IAM, S3, ECR). ArgoCD manages what it's best at (Kubernetes manifests — deployments, services, Helm charts). No overlap or conflict.

2. **Continuous reconciliation**: ArgoCD detects and corrects drift in real-time. If someone manually edits a deployment, ArgoCD reverts it within sync interval. Terraform only catches drift on next `plan/apply`.

3. **Multi-tenant app delivery**: ArgoCD's ApplicationSet generates per-tenant Applications automatically. Tenant teams can self-service deploy to their namespaces through Git PRs without cluster-admin access.

4. **Addon lifecycle**: Platform addons (Kyverno, ESO, Prometheus) are managed as ArgoCD Applications with sync waves for dependency ordering. Upgrades are a Git commit → ArgoCD sync.

5. **No existing tooling**: Starting fresh means no migration pain. ArgoCD is the most widely adopted GitOps tool with the largest community.

## Consequences

**Positive:**
- Infrastructure changes (Terraform) require explicit `apply` — safety for destructive changes
- Application changes (ArgoCD) are continuous and self-healing
- Tenant teams get self-service deployment through Git
- Clear audit trail in Git for all changes

**Negative:**
- Two deployment mechanisms to understand and maintain
- ArgoCD itself needs initial bootstrapping (Terraform deploys first ArgoCD, then ArgoCD self-manages)
- Bridge needed between Terraform outputs (e.g., cluster endpoint) and ArgoCD inputs (e.g., cluster credentials)

## Research Sources

- ArgoCD v2.11 documentation: ApplicationSet generators
- EKS Blueprints patterns: GitOps bridge
- CNCF GitOps Working Group: Principles
