# ---------------------------------------------------------------------------
# Kyverno — admission controller + baseline pod security policies
# ---------------------------------------------------------------------------

resource "helm_release" "kyverno" {
  count = var.enable_kyverno ? 1 : 0

  name             = "kyverno"
  repository       = "https://kyverno.github.io/kyverno/"
  chart            = "kyverno"
  version          = var.kyverno_chart_version
  namespace        = "kyverno"
  create_namespace = true

  set {
    name  = "admissionController.replicas"
    value = "2"
  }
  set {
    name  = "backgroundController.replicas"
    value = "1"
  }
  set {
    name  = "reportsController.replicas"
    value = "1"
  }

  depends_on = [aws_eks_node_group.this]
}

resource "helm_release" "kyverno_policies" {
  count = var.enable_kyverno ? 1 : 0

  name             = "kyverno-policies"
  repository       = "https://kyverno.github.io/kyverno/"
  chart            = "kyverno-policies"
  version          = var.kyverno_chart_version
  namespace        = "kyverno"
  create_namespace = true

  # Baseline pod security profile — blocks privileged containers, host path mounts,
  # host network/PID/IPC, and dangerous capabilities
  set {
    name  = "podSecurityStandard"
    value = "baseline"
  }
  set {
    name  = "validationFailureAction"
    value = "Enforce"
  }

  depends_on = [helm_release.kyverno]
}

# ---------------------------------------------------------------------------
# Falco — runtime threat detection
# ---------------------------------------------------------------------------

resource "helm_release" "falco" {
  count = var.enable_falco ? 1 : 0

  name             = "falco"
  repository       = "https://falcosecurity.github.io/charts"
  chart            = "falco"
  version          = var.falco_chart_version
  namespace        = "falco"
  create_namespace = true

  set {
    name  = "driver.kind"
    value = "modern_ebpf"   # eBPF driver — no kernel module required
  }
  set {
    name  = "falco.grpc.enabled"
    value = "true"
  }
  set {
    name  = "falco.grpc_output.enabled"
    value = "true"
  }
  set {
    name  = "falcosidekick.enabled"
    value = "false"   # set true to forward alerts to Slack/SNS/etc.
  }

  depends_on = [aws_eks_node_group.this]
}

# ---------------------------------------------------------------------------
# Default-deny NetworkPolicy
# Blocks all ingress/egress in each namespace unless explicitly allowed.
# Applied to: default namespace. Extend var.network_policy_namespaces as needed.
# ---------------------------------------------------------------------------

resource "kubernetes_network_policy" "default_deny" {
  count = var.enable_network_policies ? 1 : 0

  metadata {
    name      = "default-deny-all"
    namespace = "default"
  }

  spec {
    pod_selector {}   # applies to all pods

    policy_types = ["Ingress", "Egress"]

    # Allow DNS egress so pods can resolve service names
    egress {
      ports {
        protocol = "UDP"
        port     = "53"
      }
      ports {
        protocol = "TCP"
        port     = "53"
      }
    }
  }

  depends_on = [aws_eks_node_group.this]
}
