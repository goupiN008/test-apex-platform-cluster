# ADR-003: Networking Model

## Status

Accepted

## Context

The platform runs 20 HTTP microservices in an existing VPC across 2+ AZs. We need a pod networking model that provides sufficient IP capacity and an ingress pattern suitable for multi-tenant HTTP routing with SSL termination.

## Decision

**VPC CNI with Secondary IP mode** for pod networking + **ALB via AWS Load Balancer Controller v2.8** for ingress

## Alternatives Considered

### Pod Networking

| CNI Mode | Pros | Cons |
|----------|------|------|
| **Secondary IP** (chosen) | Simple; native VPC routing; no overlay; sufficient for <100 pods | Limited pods/node by ENI count |
| **Prefix Delegation** | 4-16x more pods per node; needed for high density | Unnecessary complexity at <100 pods; wastes IP blocks |
| **Custom Networking** | Pods in different CIDR than nodes; useful for IP exhaustion | Additional complexity; not needed with existing VPC capacity |

### Ingress

| Pattern | Pros | Cons |
|---------|------|------|
| **ALB via LBC** (chosen) | Native AWS integration; WAF; Cognito; path/host routing; ACM certs | AWS-specific; cost per ALB |
| **NLB** | Low latency; static IPs; TCP/UDP | No L7 routing; manual cert management |
| **Gateway API** | Multi-team friendly; standard K8s API; future direction | Newer; less tooling maturity; LBC support still maturing |
| **Nginx Ingress** | Portable; rich features | Additional component to manage; no native WAF |

## Rationale

1. **Secondary IP is sufficient**: With <100 pods on m6i.large (29 pods/node max), we need ~4-5 nodes. Secondary IP mode provides ample capacity without Prefix Delegation complexity.

2. **ALB fits HTTP-first workload**: All 20 services are HTTP. ALB provides host-based routing (`<tenant>.platform.example.com`), SSL termination via ACM, WAF integration for production, and native health checks.

3. **Per-environment ALB**: Separating prod and non-prod ALBs isolates configuration blast radius — a misconfigured staging route cannot impact production traffic.

4. **Existing VPC**: Deploying into an existing VPC means subnets already have IP space allocated. Secondary IP mode consumes IPs predictably (~1 per pod + node ENIs).

## Consequences

**Positive:**
- Simple, well-understood networking model
- Native VPC routing (no overlay, no encapsulation overhead)
- ALB provides rich L7 features (WAF, authentication, routing rules) with zero cluster-side components beyond LBC
- ACM certificates auto-renew (no cert-manager needed)

**Negative:**
- Pods/node limited by ENI secondary IPs (29 for m6i.large) — would need Prefix Delegation if scale grows 5x+
- ALB cost: ~$16/month per ALB + data processing charges (acceptable for 2 ALBs)
- AWS-specific ingress (not portable to other clouds, but portability is not a requirement)

## Research Sources

- AWS VPC CNI documentation: Secondary IP vs Prefix Delegation
- AWS Load Balancer Controller v2.8 release notes
- EKS Best Practices Guide: Networking
