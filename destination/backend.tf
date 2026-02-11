# ========================================
# Terraform Backend Configuration
# ========================================
# S3 backend for storing Terraform state remotely
# This provides state versioning and remote access

terraform {
  backend "s3" {
    bucket  = "terraform-state-route53-dest"
    key     = "route53/destination/terraform.tfstate"
    region  = "ap-south-1"
    profile = "dest-prod"
    encrypt = true
  }
}
