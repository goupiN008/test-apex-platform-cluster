locals {
  cluster_name = var.cluster_name
  region       = var.region
  account_id   = data.aws_caller_identity.current.account_id

  azs = slice(data.aws_availability_zones.available.names, 0, 3)

  gitops_addons_url      = var.gitops_repo_url
  gitops_addons_basepath = "gitops/"
  gitops_addons_path     = "addons"
  gitops_addons_revision = "main"

  aws_addons = {
    enable_aws_load_balancer_controller = true
    enable_metrics_server               = true
    enable_karpenter                    = true
    enable_external_secrets             = true
    enable_cert_manager                 = true
    enable_velero                       = true
  }

  oss_addons = {
    enable_argocd     = true
    enable_kyverno    = true
    enable_prometheus = true
    enable_grafana    = true
    enable_loki       = true
    enable_fluent_bit = true
  }

  addons = merge(local.aws_addons, local.oss_addons)

  addons_metadata = merge(
    module.eks_blueprints_addons.gitops_metadata,
    {
      aws_cluster_name = module.eks.cluster_name
      aws_region       = local.region
      aws_account_id   = local.account_id
      aws_vpc_id       = var.vpc_id
      cluster_endpoint = module.eks.cluster_endpoint
    },
    {
      karpenter_node_iam_role_name = module.karpenter.node_iam_role_name
      karpenter_queue_name         = module.karpenter.queue_name
    }
  )

  tags = var.tags
}
