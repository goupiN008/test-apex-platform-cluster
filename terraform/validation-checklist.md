# Validation Checklist — platform-cluster

## Critical Build Rules

- [x] Internet search for latest versions (not from cached knowledge)
- [x] Pattern selected and confirmed: **Pattern 2a (ArgoCD + Terraform)**
- [x] Project structure created with pattern scaffold
- [x] Required modules referenced (eks, karpenter, eks-blueprints-addons)
- [x] Configuration customized with project-specific values
- [ ] Customization patches applied — N/A (no constraints)
- [x] GitOps artifacts generated (applicationset.yaml, argocd-projects.yaml, tenants)
- [ ] `terraform fmt -check` passes — pending run
- [x] `before_compute: true` set for vpc-cni and eks-pod-identity-agent
- [x] Two-phase module architecture — N/A for Pattern 2a (ArgoCD manages addons)
- [x] All versions explicitly pinned
- [x] Multus NOT enabled
- [x] `validation-checklist.md` generated (this file)

## Version Pins

| Component | Version | Source |
|-----------|---------|--------|
| terraform-aws-modules/eks | ~> 21.24 | Terraform Registry |
| aws-ia/eks-blueprints-addons | ~> 1.19 | Terraform Registry |
| AWS provider | ~> 6.54 | Terraform Registry |
| Kubernetes provider | ~> 3.2 | Terraform Registry |
| Helm provider | ~> 3.2 | Terraform Registry |
| EKS version | 1.32 | AWS EKS standard support |
| ArgoCD Helm | 10.1.3 | argo-helm |
| Karpenter | 1.4.0 | public.ecr.aws/karpenter |
| AWS LBC | 1.12.0 | eks-charts |
| External Secrets | 0.17.0 | charts.external-secrets.io |
| Cert-Manager | v1.17.2 | charts.jetstack.io |
| Metrics Server | 3.12.2 | kubernetes-sigs |
| Velero | 8.7.0 | vmware-tanzu |
| Kyverno | 3.4.5 | kyverno.github.io |
| kube-prometheus-stack | 72.6.4 | prometheus-community |
| Loki | 6.30.0 | grafana.github.io |
| Fluent Bit | 0.49.3 | fluent.github.io |

## Security Checks

- [x] IMDSv2 enforced (hop limit = 1)
- [x] EBS volumes encrypted (gp3)
- [x] S3 buckets encrypted (KMS)
- [x] S3 public access blocked
- [x] Cluster secrets encryption enabled
- [x] Pod Identity agent deployed before compute
- [x] No secrets hardcoded in Terraform
- [x] Endpoint access: public + private (workshop env)

## Deployment Steps

```bash
cd projects/platform-cluster/code
terraform init -backend-config=configs/backend.hcl
terraform plan
terraform apply

# After apply:
aws eks update-kubeconfig --name platform-cluster --region us-east-1
kubectl apply -f gitops/bootstrap/argocd-projects.yaml
kubectl apply -f gitops/addons/applicationset.yaml
kubectl apply -f gitops/tenants/applicationset.yaml
```
