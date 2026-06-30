output "namespace_dev" {
  description = "Nom du namespace dev"
  value       = kubernetes_namespace.todo_api_dev.metadata[0].name
}

output "namespace_prod" {
  description = "Nom du namespace prod"
  value       = kubernetes_namespace.todo_api_prod.metadata[0].name
}

output "service_account_dev" {
  description = "ServiceAccount dans le namespace dev"
  value       = "${kubernetes_namespace.todo_api_dev.metadata[0].name}/${kubernetes_service_account.todo_api_dev.metadata[0].name}"
}

output "service_account_prod" {
  description = "ServiceAccount dans le namespace prod"
  value       = "${kubernetes_namespace.todo_api_prod.metadata[0].name}/${kubernetes_service_account.todo_api_prod.metadata[0].name}"
}
