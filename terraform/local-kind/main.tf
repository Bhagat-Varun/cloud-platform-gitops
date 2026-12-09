resource "null_resource" "kind_cluster" {
  triggers = {
    cluster_name = var.cluster_name
    config_sha   = filebase64sha256("${path.module}/kind-config.yaml")
  }

  provisioner "local-exec" {
    interpreter = ["bash", "-c"]
    command     = <<-EOT
      set -euo pipefail
      if kind get clusters | grep -qx '${var.cluster_name}'; then
        echo "kind cluster '${var.cluster_name}' already exists; reusing it."
      else
        kind create cluster \
          --name '${var.cluster_name}' \
          --config '${path.module}/kind-config.yaml' \
          --wait 240s
      fi
      kubectl cluster-info --context 'kind-${var.cluster_name}'
      kubectl get nodes -o wide
    EOT
  }

  provisioner "local-exec" {
    when        = destroy
    interpreter = ["bash", "-c"]
    command     = "kind delete cluster --name '${self.triggers.cluster_name}'"
  }
}
