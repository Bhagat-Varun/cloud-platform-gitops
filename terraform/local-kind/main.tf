resource "null_resource" "kind_cluster" {
  triggers = {
    cluster_name = var.cluster_name
    kind_bin     = var.kind_bin
    kubectl_bin  = var.kubectl_bin
    config_sha   = filebase64sha256("${path.module}/kind-config.yaml")
  }

  provisioner "local-exec" {
    interpreter = ["bash", "-c"]
    command     = <<-EOT
      set -euo pipefail
      if ${var.kind_bin} get clusters | grep -qx '${var.cluster_name}'; then
        echo "kind cluster '${var.cluster_name}' already exists; reusing it."
      else
        ${var.kind_bin} create cluster \
          --name '${var.cluster_name}' \
          --config '${path.module}/kind-config.yaml' \
          --wait 240s
      fi
      ${var.kubectl_bin} cluster-info --context 'kind-${var.cluster_name}'
      ${var.kubectl_bin} get nodes -o wide
    EOT
  }

  provisioner "local-exec" {
    when        = destroy
    interpreter = ["bash", "-c"]
    command     = "${self.triggers.kind_bin} delete cluster --name '${self.triggers.cluster_name}'"
  }
}
