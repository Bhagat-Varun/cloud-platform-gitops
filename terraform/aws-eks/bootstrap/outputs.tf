output "state_bucket" {
  description = "S3 bucket to reference in backend.hcl."
  value       = aws_s3_bucket.state.id
}

output "lock_table" {
  description = "DynamoDB table to reference in backend.hcl."
  value       = aws_dynamodb_table.locks.id
}

output "backend_hcl" {
  description = "Paste this into terraform/aws-eks/backend.hcl."
  value       = <<-EOT
    bucket         = "${aws_s3_bucket.state.id}"
    key            = "eks/terraform.tfstate"
    region         = "${var.region}"
    encrypt        = true
    dynamodb_table = "${aws_dynamodb_table.locks.id}"
  EOT
}
