output "cluster_name" {
  description = "kind cluster name."
  value       = var.cluster_name
}

output "kubectl_context" {
  description = "kubectl context to use after creation."
  value       = "kind-${var.cluster_name}"
}

output "next_command" {
  description = "Copy/paste command to verify the cluster."
  value       = "kubectl --context kind-${var.cluster_name} get nodes -o wide"
}
