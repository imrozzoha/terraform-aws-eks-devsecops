# terraform-aws-eks-devsecops

A Terraform module for deploying a production-hardened Amazon EKS cluster with security controls built in — KMS secrets encryption, IMDSv2-enforced nodes, Kyverno admission policies, Falco runtime detection, VPC network policies, and IRSA for least-privilege pod IAM.

[![Terraform](https://img.shields.io/badge/terraform-%3E%3D1.6-purple)](https://www.terraform.io/)
[![AWS Provider](https://img.shields.io/badge/aws-%3E%3D5.0-orange)](https://registry.terraform.io/providers/hashicorp/aws/latest)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

---

## Security controls

| Control | Implementation | Toggle |
|---------|---------------|--------|
| Secrets encryption | AWS KMS envelope encryption on etcd | `enable_secrets_encryption` |
| IMDSv2 enforced | Launch template `http_tokens = required`, hop limit = 1 | Always on |
| Encrypted node volumes | EBS gp3, KMS-encrypted, deleted on termination | Always on |
| SSM access | AmazonSSMManagedInstanceCore — no SSH required | Always on |
| Control plane audit logging | API, audit, authenticator, controller, scheduler | `cluster_log_types` |
| Private API endpoint | No public Kubernetes API exposure | `cluster_endpoint_private_access` |
| Kyverno baseline policies | Blocks privileged containers, hostPath, host network/PID/IPC | `enable_kyverno` |
| Falco runtime detection | eBPF driver — syscall-level threat detection | `enable_falco` |
| Network policies | Default-deny ingress/egress + DNS allow | `enable_network_policies` |
| IRSA | OIDC-bound pod IAM roles, no node-level credentials | `irsa_roles` |
| VPC CNI network policy | Kernel-enforced pod-to-pod network policy | `enable_network_policies` |

---

## Architecture

```
AWS Account
└── VPC (caller-provided)
    ├── Private Subnets
    │   ├── EKS Control Plane (private endpoint only)
    │   │   ├── Secrets encrypted with KMS
    │   │   └── Audit logs → CloudWatch
    │   └── Managed Node Group
    │       ├── Launch Template
    │       │   ├── IMDSv2 required (hop limit = 1)
    │       │   └── EBS gp3 encrypted root volume
    │       └── Node IAM Role (least-privilege + SSM)
    │
    └── EKS Add-ons
        ├── vpc-cni          (network policy enforcement enabled)
        ├── coredns
        ├── kube-proxy
        └── aws-ebs-csi-driver

Kubernetes cluster (in-cluster):
├── kyverno/            ← Admission controller
│   └── kyverno-policies (baseline: blocks privileged, hostPath, etc.)
├── falco/              ← eBPF runtime threat detection
└── default/
    └── NetworkPolicy: default-deny-all (+ DNS egress allow)

IAM:
└── OIDC Provider → IRSA roles (per service account)
```

---

## Usage

### Basic cluster

```hcl
module "eks" {
  source  = "imrozzoha/eks-devsecops/aws"
  version = "~> 1.0"

  cluster_name = "my-cluster"
  vpc_id       = "vpc-0123456789abcdef0"
  subnet_ids   = ["subnet-aaa", "subnet-bbb", "subnet-ccc"]

  tags = { Environment = "dev" }
}
```

### Production-hardened cluster

```hcl
module "eks" {
  source  = "imrozzoha/eks-devsecops/aws"
  version = "~> 1.0"

  cluster_name       = "prod-cluster"
  kubernetes_version = "1.31"
  vpc_id             = module.vpc.vpc_id
  subnet_ids         = module.vpc.private_subnet_ids

  cluster_endpoint_private_access = true
  cluster_endpoint_public_access  = false

  enable_secrets_encryption = true
  enable_kyverno            = true
  enable_falco              = true
  enable_network_policies   = true

  node_instance_types = ["m5.large"]
  node_desired_size   = 3
  node_min_size       = 2
  node_max_size       = 10
  node_disk_size_gb   = 100

  irsa_roles = {
    "my-app" = {
      namespace       = "production"
      service_account = "my-app"
      policy_arns     = ["arn:aws:iam::aws:policy/AmazonS3ReadOnlyAccess"]
    }
  }

  tags = { Environment = "production", ManagedBy = "terraform" }
}
```

### Configure kubectl and Helm providers

The module needs `kubernetes` and `helm` providers configured in the calling module:

```hcl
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
```

---

## Examples

| Example | Description |
|---------|-------------|
| [basic](examples/basic/) | Minimal cluster — no security addons |
| [hardened](examples/hardened/) | Full production hardening with IRSA |

---

## IRSA

IRSA (IAM Roles for Service Accounts) provides pod-level AWS credentials via OIDC — no instance profile credentials shared across all pods on a node.

```hcl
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
          Action   = ["secretsmanager:GetSecretValue"]
          Resource = "arn:aws:secretsmanager:*:*:secret:my-app/*"
        }]
      })
    }
  }
}
```

Annotate the Kubernetes service account:
```yaml
apiVersion: v1
kind: ServiceAccount
metadata:
  name: data-processor
  namespace: data
  annotations:
    eks.amazonaws.com/role-arn: <module.eks.irsa_role_arns["data-processor"]>
```

---

## Requirements

| Name | Version |
|------|---------|
| terraform | >= 1.6 |
| aws | >= 5.0 |
| kubernetes | >= 2.23 |
| helm | >= 2.12 |
| tls | >= 4.0 |

---

## Inputs

| Name | Description | Default |
|------|-------------|---------|
| `cluster_name` | EKS cluster name | required |
| `vpc_id` | VPC ID | required |
| `subnet_ids` | Subnet IDs (private recommended) | required |
| `kubernetes_version` | Kubernetes version | `"1.31"` |
| `cluster_endpoint_private_access` | Enable private API endpoint | `true` |
| `cluster_endpoint_public_access` | Enable public API endpoint | `false` |
| `node_instance_types` | Node instance types | `["t3.medium"]` |
| `node_desired_size` | Desired node count | `2` |
| `node_min_size` | Minimum node count | `1` |
| `node_max_size` | Maximum node count | `5` |
| `node_disk_size_gb` | Node root volume size (GB) | `50` |
| `enable_secrets_encryption` | KMS envelope encryption for secrets | `true` |
| `kms_key_arn` | Existing KMS key ARN (creates new if empty) | `""` |
| `cluster_log_types` | Control plane log types | all 5 types |
| `enable_kyverno` | Install Kyverno + baseline policies | `true` |
| `enable_falco` | Install Falco runtime detection | `true` |
| `enable_network_policies` | Deploy default-deny NetworkPolicy | `true` |
| `irsa_roles` | IRSA role configurations | `{}` |
| `tags` | Resource tags | `{}` |

## Outputs

| Name | Description |
|------|-------------|
| `cluster_name` | EKS cluster name |
| `cluster_arn` | EKS cluster ARN |
| `cluster_endpoint` | API server endpoint |
| `cluster_certificate_authority_data` | CA data (sensitive) |
| `oidc_provider_arn` | OIDC provider ARN |
| `oidc_provider_url` | OIDC provider URL |
| `node_role_arn` | Node IAM role ARN |
| `irsa_role_arns` | Map of IRSA role name → ARN |
| `kms_key_arn` | Secrets encryption KMS key ARN |
| `configure_kubectl` | kubectl config command |

---

## License

MIT — see [LICENSE](LICENSE).

---

## Author

**Imrozzoha Chowdhury** — Senior Staff DevSecOps & Platform Engineer
[imrozzoha.com](https://imrozzoha.com) · [LinkedIn](https://linkedin.com/in/imrozzoha)
