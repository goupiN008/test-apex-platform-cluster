# platform-cluster — EKS Architecture Design

Multi-tenant SaaS platform on Amazon EKS for 5-6 teams, single cluster, multi-environment (dev/staging/prod).

## Quick Navigation

| Document | Purpose |
|----------|---------|
| [System Architecture](architecture/system-architecture.md) | Full cluster architecture with Mermaid diagrams |
| [ADRs](architecture/architecture-decision-records/) | 8 Architecture Decision Records |
| [Diagrams](diagrams/) | 6 Mermaid diagram source files (.mmd) |
| [Input Assessment](appendices/input-assessment-analysis.md) | Stage 1: Requirements extraction |
| [Validation Report](appendices/architecture-integration-validation.md) | Stage 3: Integration validation (92/100) |
| [Quality Score](appendices/iterations/score-sheet-iteration-1.md) | Stage 4: Quality review (91/100) |
| [AGENTS.md](AGENTS.md) | Machine-readable handoff for eks-build |

## Key Decisions

| Component | Choice |
|-----------|--------|
| EKS Version | 1.30 (Standard) |
| Compute | Karpenter v1.0 (x86, Bottlerocket) |
| Networking | VPC CNI Secondary IP + ALB |
| Addons | ArgoCD v2.11 + Terraform (Pattern 2a) |
| Security | Pod Identity + PSA Restricted + Kyverno + ESO |
| Observability | Prometheus + Grafana + Loki + FluentBit |
| Multi-tenancy | Medium (NS + RBAC + NetPol + Quotas + Kyverno) |
| DR | Velero + GitOps recovery |

## Diagrams

All diagrams are in Mermaid format (`.mmd` files in `diagrams/`). Render with:
- VS Code: Mermaid Preview extension
- GitHub: Renders natively in markdown
- CLI: `mmdc -i diagram.mmd -o output.png -b white -s 4` (requires headless browser)

| Diagram | Description |
|---------|-------------|
| cluster-topology.mmd | Full cluster architecture with all components |
| network-architecture.mmd | VPC, subnet layout, AZ spread |
| addon-dependencies.mmd | Layered addon dependency graph |
| observability-flow.mmd | Metrics and logs collection pipeline |
| multi-tenancy-isolation.mmd | Five-layer isolation model |
| request-flow.mmd | End-to-end HTTP request sequence |

## Next Steps

Run `/apex:eks-build` to generate Terraform code from this design. The build agent reads `AGENTS.md` for configuration.
