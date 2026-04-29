terraform {
  required_version = ">= 1.6"
  required_providers {
    aws        = { source = "hashicorp/aws",        version = ">= 5.0" }
    kubernetes = { source = "hashicorp/kubernetes", version = ">= 2.23" }
    helm       = { source = "hashicorp/helm",       version = ">= 2.12" }
    tls        = { source = "hashicorp/tls",        version = ">= 4.0" }
  }
}

provider "aws" { region = "ap-southeast-2" }

provider "kubernetes" {
  host                   = module.eks.cluster_endpoint
  cluster_ca_certificate = base64decode(module.eks.cluster_certificate_authority_data)
  exec {
    api_version = "client.authentication.k8s.io/v1beta1"
    command     = "aws"
    args        = ["eks", "get-token", "--cluster-name", module.eks.cluster_name, "--region", "ap-southeast-2"]
  }
}

provider "helm" {
  kubernetes {
    host                   = module.eks.cluster_endpoint
    cluster_ca_certificate = base64decode(module.eks.cluster_certificate_authority_data)
    exec {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "aws"
      args        = ["eks", "get-token", "--cluster-name", module.eks.cluster_name, "--region", "ap-southeast-2"]
    }
  }
}

# Production-hardened cluster — all security features enabled
module "eks" {
  source = "../../"

  cluster_name       = "my-hardened-cluster"
  kubernetes_version = "1.31"
  vpc_id             = "vpc-0123456789abcdef0"
  subnet_ids         = ["subnet-aaa", "subnet-bbb", "subnet-ccc"]

  # Private endpoint only — no public API access
  cluster_endpoint_private_access = true
  cluster_endpoint_public_access  = false

  # Full control plane audit logging
  cluster_log_types = ["api", "audit", "authenticator", "controllerManager", "scheduler"]

  # KMS secrets encryption (new key auto-created)
  enable_secrets_encryption = true

  # Security addons
  enable_kyverno          = true
  enable_falco            = true
  enable_network_policies = true

  # Node group — encrypted EBS, IMDSv2 enforced
  node_instance_types = ["m5.large"]
  node_desired_size   = 3
  node_min_size       = 2
  node_max_size       = 10
  node_disk_size_gb   = 100

  # IRSA — pod-level S3 read access for the data-processor service account
  irsa_roles = {
    "data-processor" = {
      namespace       = "data"
      service_account = "data-processor"
      policy_arns     = ["arn:aws:iam::aws:policy/AmazonS3ReadOnlyAccess"]
    }
    "external-secrets" = {
      namespace       = "external-secrets"
      service_account = "external-secrets"
      inline_policies = {
        "secrets-manager" = jsonencode({
          Version = "2012-10-17"
          Statement = [{
            Effect   = "Allow"
            Action   = ["secretsmanager:GetSecretValue", "secretsmanager:DescribeSecret"]
            Resource = "arn:aws:secretsmanager:ap-southeast-2:*:secret:my-app/*"
          }]
        })
      }
    }
  }

  tags = {
    Environment = "production"
    ManagedBy   = "terraform"
    Security    = "hardened"
  }
}

output "configure_kubectl" { value = module.eks.configure_kubectl }
output "oidc_provider_arn" { value = module.eks.oidc_provider_arn }
output "irsa_role_arns"    { value = module.eks.irsa_role_arns }
output "kms_key_arn"       { value = module.eks.kms_key_arn }
