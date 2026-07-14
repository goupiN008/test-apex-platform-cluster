variable "region" {
  description = "AWS region"
  type        = string
  default     = "us-east-1"
}

variable "cluster_name" {
  description = "EKS cluster name"
  type        = string
  default     = "platform-cluster"
}

variable "cluster_version" {
  description = "EKS Kubernetes version"
  type        = string
  default     = "1.32"
}

variable "vpc_id" {
  description = "VPC ID for the EKS cluster"
  type        = string
  default     = "vpc-0a2c4745ea49d3665"
}

variable "subnet_ids" {
  description = "Subnet IDs for the EKS cluster"
  type        = list(string)
  default = [
    "subnet-0e5430ff9ae514bb2", # us-east-1a
    "subnet-023270a76f29ad79f", # us-east-1b
    "subnet-0e17648c2ce07a3aa", # us-east-1c
  ]
}

variable "environment" {
  description = "Environment name"
  type        = string
  default     = "production"
}

variable "gitops_repo_url" {
  description = "GitOps repository URL for ArgoCD"
  type        = string
  default     = "https://github.com/goupiN008/test-apex-platform-cluster.git"
}

variable "tags" {
  description = "Common tags for all resources"
  type        = map(string)
  default = {
    Project     = "platform-cluster"
    Environment = "production"
    ManagedBy   = "terraform"
  }
}
