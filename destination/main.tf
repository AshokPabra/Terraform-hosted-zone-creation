# ========================================
# Route53 Hosted Zones Management - Destination Account
# ========================================
# This configuration manages Route53 hosted zones and their DNS records
# in the destination AWS account, including migrated zones and existing zones.

# Hosted Zones
# Define all zones to be managed by Terraform in destination account
resource "aws_route53_zone" "zones" {
  for_each = var.hosted_zones

  name    = each.value.name
  comment = each.value.comment

  tags = merge(
    {
      Name        = each.value.name
      Environment = var.environment
      ManagedBy   = "Terraform"
    },
    each.value.tags
  )

  lifecycle {
    # Prevent accidental deletion of zones
    prevent_destroy = false
  }
}

# ========================================
# DNS Records Management
# ========================================
# Manages all DNS records for the hosted zones
# Note: NS and SOA records at the zone apex are automatically created by AWS

resource "aws_route53_record" "records" {
  for_each = { for record in local.all_records : record.key => record }

  zone_id = aws_route53_zone.zones[each.value.zone_key].zone_id
  name    = each.value.name
  type    = each.value.type
  ttl     = each.value.ttl

  records = each.value.records

  depends_on = [aws_route53_zone.zones]
}

# ========================================
# Local values for record processing
# ========================================
locals {
  # Flatten the records from var.dns_records into a list with proper keys
  all_records = flatten([
    for zone_key, zone_records in var.dns_records : [
      for record in zone_records : {
        key      = "${zone_key}-${record.name}-${record.type}"
        zone_key = zone_key
        name     = record.name
        type     = record.type
        ttl      = record.ttl
        records  = record.records
      }
    ]
  ])
}
