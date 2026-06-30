variable "team_name" {
  description = "corp-platform"
  type        = string
  default     = "corp-platform"
}

variable "environments" {
  description = "Environnements à provisionner"
  type        = list(string)
  default     = ["todo-api-dev", "todo-api-prod"]
}

variable "cluster_endpoint" {
  description = "Endpoint de l'API server Kubernetes (in-cluster par défaut)"
  type        = string
  default     = "https://kubernetes.default.svc"
}
