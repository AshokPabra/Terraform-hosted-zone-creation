variable "profile" {
  description = "AWS profile to use for authentication (destination account)"
  type        = string
}

variable "region" {
  description = "AWS region for Route53 (global service, but required for provider)"
  type        = string
  default     = "us-east-1"
}

variable "environment" {
  description = "Environment name (e.g., production, staging)"
  type        = string
  default     = "production"
}

# ========================================
# Hosted Zones Configuration
# ========================================
variable "hosted_zones" {
  description = "Map of hosted zones to manage in destination account"
  type = map(object({
    name                = string
    comment             = string
    tags                = map(string)
    migrated_from_source = optional(bool, false)
  }))
  default = {}
}

# ========================================
# DNS Records Configuration
# ========================================
variable "dns_records" {
  description = "DNS records for each hosted zone"
  type = map(list(object({
    name    = string
    type    = string
    ttl     = number
    records = list(string)
  })))
  default = {}
}
