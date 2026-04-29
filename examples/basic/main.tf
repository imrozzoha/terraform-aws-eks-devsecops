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

# Configure kubernetes + helm providers using cluster outputs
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

# Minimal cluster — no security addons, public endpoint for demo access
module "eks" {
  source = "../../"

  cluster_name   = "my-basic-cluster"
  vpc_id         = "vpc-0123456789abcdef0"
  subnet_ids     = ["subnet-aaa", "subnet-bbb", "subnet-ccc"]

  cluster_endpoint_public_access  = true
  cluster_endpoint_private_access = true

  enable_kyverno          = false
  enable_falco            = false
  enable_network_policies = false
  enable_secrets_encryption = false

  node_instance_types = ["t3.medium"]
  node_desired_size   = 2

  tags = { Environment = "dev", ManagedBy = "terraform" }
}

output "configure_kubectl" { value = module.eks.configure_kubectl }
output "cluster_endpoint"  { value = module.eks.cluster_endpoint }
