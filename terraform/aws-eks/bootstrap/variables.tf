variable "region" {
  description = "AWS region for the remote state backend."
  type        = string
  default     = "ap-south-1"
}

variable "state_bucket_prefix" {
  description = "Prefix for the S3 state bucket; a random suffix is appended."
  type        = string
  default     = "cloud-platform-gitops-tfstate"
}

variable "lock_table_prefix" {
  description = "Prefix for the DynamoDB lock table; a random suffix is appended."
  type        = string
  default     = "cloud-platform-gitops-tflocks"
}
