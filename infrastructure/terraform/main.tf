terraform {
  required_version = ">= 1.5"
  required_providers {
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.25"
    }
  }
  # State stocké dans un Kubernetes Secret via le Terraform Controller
  # Ne jamais utiliser de backend local ou committé
  # backend "kubernetes" configuré par le Terraform Controller (Flux TF)
}

provider "kubernetes" {
  # En mode Terraform Controller, le provider utilise le kubeconfig in-cluster
  # Aucune référence à un kubeconfig local
}

# ──────────────────────────────────────────────
# NAMESPACES
# ──────────────────────────────────────────────

resource "kubernetes_namespace" "todo_api_dev" {
  metadata {
    name = "todo-api-dev"
    labels = {
      team                       = var.team_name
      environment                = "dev"
      "app.kubernetes.io/name"   = "todo-api"
      "app.kubernetes.io/part-of" = "todo"
    }
  }
}

resource "kubernetes_namespace" "todo_api_prod" {
  metadata {
    name = "todo-api-prod"
    labels = {
      team                       = var.team_name
      environment                = "prod"
      "app.kubernetes.io/name"   = "todo-api"
      "app.kubernetes.io/part-of" = "todo"
    }
  }
}

# ──────────────────────────────────────────────
# SERVICE ACCOUNTS
# ──────────────────────────────────────────────

resource "kubernetes_service_account" "todo_api_dev" {
  metadata {
    name      = "todo-api"
    namespace = kubernetes_namespace.todo_api_dev.metadata[0].name
    labels = {
      team = var.team_name
      app  = "todo-api"
    }
  }
}

resource "kubernetes_service_account" "todo_api_prod" {
  metadata {
    name      = "todo-api"
    namespace = kubernetes_namespace.todo_api_prod.metadata[0].name
    labels = {
      team = var.team_name
      app  = "todo-api"
    }
  }
}

# ──────────────────────────────────────────────
# RBAC — Roles et RoleBindings
# ──────────────────────────────────────────────

resource "kubernetes_role" "todo_api_reader" {
  for_each = toset([
    kubernetes_namespace.todo_api_dev.metadata[0].name,
    kubernetes_namespace.todo_api_prod.metadata[0].name,
  ])

  metadata {
    name      = "todo-api-reader"
    namespace = each.key
    labels    = { team = var.team_name }
  }

  rule {
    api_groups = [""]
    resources  = ["pods", "services", "endpoints", "configmaps"]
    verbs      = ["get", "list", "watch"]
  }

  rule {
    api_groups = ["apps", "argoproj.io"]
    resources  = ["deployments", "replicasets", "rollouts"]
    verbs      = ["get", "list", "watch"]
  }
}

resource "kubernetes_role_binding" "todo_api_reader" {
  for_each = toset([
    kubernetes_namespace.todo_api_dev.metadata[0].name,
    kubernetes_namespace.todo_api_prod.metadata[0].name,
  ])

  metadata {
    name      = "todo-api-reader"
    namespace = each.key
    labels    = { team = var.team_name }
  }

  role_ref {
    api_group = "rbac.authorization.k8s.io"
    kind      = "Role"
    name      = "todo-api-reader"
  }

  subject {
    kind      = "ServiceAccount"
    name      = "todo-api"
    namespace = each.key
  }
}

# ──────────────────────────────────────────────
# NETWORK POLICIES
# ──────────────────────────────────────────────

resource "kubernetes_network_policy" "todo_api_dev" {
  metadata {
    name      = "todo-api-allow-ingress"
    namespace = kubernetes_namespace.todo_api_dev.metadata[0].name
    labels    = { team = var.team_name }
  }

  spec {
    pod_selector {
      match_labels = { app = "todo-api" }
    }

    # Autoriser uniquement le trafic entrant sur port 3000
    ingress {
      ports {
        port     = "3000"
        protocol = "TCP"
      }
    }

    # Autoriser tout le trafic sortant (accès DB, DNS, etc.)
    egress {}

    policy_types = ["Ingress", "Egress"]
  }
}

resource "kubernetes_network_policy" "todo_api_prod" {
  metadata {
    name      = "todo-api-allow-ingress"
    namespace = kubernetes_namespace.todo_api_prod.metadata[0].name
    labels    = { team = var.team_name }
  }

  spec {
    pod_selector {
      match_labels = { app = "todo-api" }
    }

    ingress {
      ports {
        port     = "3000"
        protocol = "TCP"
      }
    }

    egress {}

    policy_types = ["Ingress", "Egress"]
  }
}

resource "kubernetes_network_policy" "deny_cross_namespace_prod" {
  metadata {
    name      = "deny-cross-namespace"
    namespace = kubernetes_namespace.todo_api_prod.metadata[0].name
    labels    = { team = var.team_name }
  }

  spec {
    pod_selector {}

    # Bloquer tout trafic entrant inter-namespace non autorisé
    ingress {
      from {
        pod_selector {}
      }
    }

    policy_types = ["Ingress"]
  }
}
