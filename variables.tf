# ---------------------------------------------------------------------------
# Cluster identity
# ---------------------------------------------------------------------------

variable "cluster_name" {
  description = "Name of the EKS cluster. Used as prefix for all related resources."
  type        = string
}

variable "kubernetes_version" {
  description = "Kubernetes version for the EKS control plane."
  type        = string
  default     = "1.31"
}

# ---------------------------------------------------------------------------
# Networking
# ---------------------------------------------------------------------------

variable "vpc_id" {
  description = "VPC ID where the EKS cluster will be deployed."
  type        = string
}

variable "subnet_ids" {
  description = "Subnet IDs for EKS control plane and node groups. Use private subnets for production."
  type        = list(string)
}

variable "cluster_endpoint_private_access" {
  description = "Enable private API server endpoint (recommended for production)."
  type        = bool
  default     = true
}

variable "cluster_endpoint_public_access" {
  description = "Enable public API server endpoint. Disable for fully private clusters."
  type        = bool
  default     = false
}

variable "cluster_endpoint_public_access_cidrs" {
  description = "CIDRs allowed to reach the public API endpoint (when public access is enabled)."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

# ---------------------------------------------------------------------------
# Node group
# ---------------------------------------------------------------------------

variable "node_instance_types" {
  description = "EC2 instance types for the managed node group."
  type        = list(string)
  default     = ["t3.medium"]
}

variable "node_desired_size" {
  description = "Desired number of nodes."
  type        = number
  default     = 2
}

variable "node_min_size" {
  description = "Minimum number of nodes."
  type        = number
  default     = 1
}

variable "node_max_size" {
  description = "Maximum number of nodes."
  type        = number
  default     = 5
}

variable "node_disk_size_gb" {
  description = "Root EBS volume size in GB for each node."
  type        = number
  default     = 50
}

variable "node_ami_type" {
  description = "AMI type for nodes (AL2_x86_64, AL2_ARM_64, BOTTLEROCKET_x86_64, etc.)."
  type        = string
  default     = "AL2_x86_64"
}

# ---------------------------------------------------------------------------
# Security — secrets encryption
# ---------------------------------------------------------------------------

variable "enable_secrets_encryption" {
  description = "Encrypt Kubernetes secrets at rest using AWS KMS."
  type        = bool
  default     = true
}

variable "kms_key_arn" {
  description = "ARN of an existing KMS key for secrets encryption. If empty, a new key is created."
  type        = string
  default     = ""
}

# ---------------------------------------------------------------------------
# Security — control plane logging
# ---------------------------------------------------------------------------

variable "cluster_log_types" {
  description = "EKS control plane log types to enable."
  type        = list(string)
  default     = ["api", "audit", "authenticator", "controllerManager", "scheduler"]
}

# ---------------------------------------------------------------------------
# Security — addons
# ---------------------------------------------------------------------------

variable "enable_kyverno" {
  description = "Install Kyverno admission controller with baseline pod security policies."
  type        = bool
  default     = true
}

variable "kyverno_chart_version" {
  description = "Kyverno Helm chart version."
  type        = string
  default     = "3.2.6"
}

variable "enable_falco" {
  description = "Install Falco runtime threat detection."
  type        = bool
  default     = true
}

variable "falco_chart_version" {
  description = "Falco Helm chart version."
  type        = string
  default     = "4.4.0"
}

variable "enable_network_policies" {
  description = "Deploy default-deny NetworkPolicy in all namespaces (requires network policy enforcement in VPC CNI)."
  type        = bool
  default     = true
}

# ---------------------------------------------------------------------------
# IRSA — pod-level IAM roles
# ---------------------------------------------------------------------------

variable "irsa_roles" {
  description = <<-EOT
    Map of IRSA role configurations. Each creates an IAM role bound to a
    Kubernetes service account via OIDC.

    Example:
      irsa_roles = {
        "my-app" = {
          namespace       = "default"
          service_account = "my-app"
          policy_arns     = ["arn:aws:iam::aws:policy/AmazonS3ReadOnlyAccess"]
          inline_policies = {}
        }
      }
  EOT
  type = map(object({
    namespace       = string
    service_account = string
    policy_arns     = optional(list(string), [])
    inline_policies = optional(map(string), {})
  }))
  default = {}
}

# ---------------------------------------------------------------------------
# Tags
# ---------------------------------------------------------------------------

variable "tags" {
  description = "Tags applied to all resources."
  type        = map(string)
  default     = {}
}
