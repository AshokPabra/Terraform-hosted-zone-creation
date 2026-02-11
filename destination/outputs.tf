# ========================================
# Outputs
# ========================================
output "zone_ids" {
  description = "Map of zone names to their IDs"
  value = {
    for k, zone in aws_route53_zone.zones : k => zone.zone_id
  }
}

output "zone_name_servers" {
  description = "Map of zone names to their nameservers - UPDATE THESE AT YOUR DOMAIN REGISTRAR"
  value = {
    for k, zone in aws_route53_zone.zones : k => zone.name_servers
  }
}

output "zone_details" {
  description = "Detailed information about all managed zones"
  value = {
    for k, zone in aws_route53_zone.zones : k => {
      zone_id      = zone.zone_id
      name         = zone.name
      name_servers = zone.name_servers
      tags         = zone.tags
      migrated     = lookup(var.hosted_zones[k], "migrated_from_source", false)
    }
  }
}

output "record_count" {
  description = "Count of managed DNS records per zone"
  value = {
    for zone_key in keys(var.hosted_zones) : zone_key => length([
      for record in local.all_records : record if record.zone_key == zone_key
    ])
  }
}

output "migration_summary" {
  description = "Summary of migrated vs existing zones"
  value = {
    total_zones = length(var.hosted_zones)
    migrated_zones = length([
      for k, v in var.hosted_zones : k if lookup(v, "migrated_from_source", false)
    ])
    existing_zones = length([
      for k, v in var.hosted_zones : k if !lookup(v, "migrated_from_source", false)
    ])
  }
}

# Formatted nameservers for easy copying to registrar
output "nameservers_for_registrar" {
  description = "Formatted nameservers for each zone - copy these to your domain registrar"
  value = {
    for k, zone in aws_route53_zone.zones : zone.name => join("\n", zone.name_servers)
  }
}
