variable "cluster_name" {
  description = "Name of the local kind cluster."
  type        = string
  default     = "cloud-platform"
}

variable "kind_bin" {
  description = "kind executable name. Use kind.exe on Windows Git Bash, kind on WSL/Linux/macOS."
  type        = string
  default     = "kind"
}

variable "kubectl_bin" {
  description = "kubectl executable that reads the kubeconfig kind wrote to."
  type        = string
  default     = "kubectl"
}
