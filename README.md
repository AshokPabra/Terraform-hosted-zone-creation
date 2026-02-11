# Route53 Hosted Zone Migration

This project provides a complete toolkit for migrating AWS Route53 hosted zones between AWS accounts using Terraform and automation scripts.

## 📋 Overview

Migrating a Route53 hosted zone involves:
1. Exporting the current zone configuration
2. Creating a new zone in the destination account
3. Updating NS records at the domain registrar
4. Migrating all DNS records
5. Validating the migration
6. Cleaning up the old zone (after validation period)

## 🎯 Claude Code Skill

This project includes a Claude Code skill for guided migration:

```bash
/route53-migrate
```

This interactive skill will guide you through each step safely.

## 📁 Project Structure

```
route-53/
├── .claude/
│   ├── config.json              # Skill configuration
│   └── skills/
│       └── route53-migrate.md   # Migration skill guide
├── source/                       # Terraform for source account
│   ├── main.tf
│   ├── variables.tf
│   └── provider.tf
├── destination/                  # Terraform for destination account
│   ├── main.tf
│   ├── variables.tf
│   ├── provider.tf
│   └── outputs.tf
├── scripts/                      # Automation scripts
│   ├── export-zone.sh           # Export zone from source
│   ├── migrate-records.sh       # Migrate DNS records
│   └── validate-migration.sh    # Validate migration
└── README.md
```

## 🚀 Quick Start

### Prerequisites

1. **AWS CLI** configured with profiles for both accounts:
   ```bash
   aws configure --profile source-prod
   aws configure --profile dest-prod
   ```

2. **Terraform** installed (v1.0+):
   ```bash
   terraform --version
   ```

3. **Required IAM Permissions**:
   - Source Account: `route53:Get*`, `route53:List*`
   - Destination Account: `route53:*` (for creating and managing zones)

4. **Command-line tools**: `jq`, `dig` (dnsutils)

### Step-by-Step Migration

#### Step 1: Export Source Zone

```bash
./scripts/export-zone.sh source-prod example.com
```

This creates:
- `source-zone-export.json` - Zone metadata
- `records-backup.json` - All DNS records

#### Step 2: Review Exported Data

```bash
# Check zone details
jq '.HostedZone' source-zone-export.json

# Count records by type
jq '.ResourceRecordSets | group_by(.Type) | map({type: .[0].Type, count: length})' records-backup.json
```

#### Step 3: Create Destination Zone

```bash
cd destination
terraform init
terraform plan -var="domain_name=example.com" -var="profile=dest-prod"
terraform apply -var="domain_name=example.com" -var="profile=dest-prod"
```

**CRITICAL**: Save the NS records from the output!

#### Step 4: Update Domain Registrar

Update your domain registrar with the new NS records from Step 3.

**⏰ Wait 48-72 hours** for full DNS propagation before proceeding.

#### Step 5: Migrate Records

After NS propagation:

```bash
./scripts/migrate-records.sh source-prod dest-prod example.com
```

This script:
- Exports all records from source zone
- Filters out zone-specific records (NS, SOA at apex)
- Creates records in destination zone
- Waits for changes to propagate

#### Step 6: Validate Migration

```bash
./scripts/validate-migration.sh example.com
```

This checks:
- NS record resolution
- SOA record presence
- Common record types (A, CNAME, MX, TXT)
- DNS consistency across multiple resolvers

#### Step 7: Monitor and Test

**Critical validation period: 7+ days**

- Monitor application logs for DNS errors
- Test all subdomains and services
- Verify email delivery (if using MX records)
- Check SSL/TLS certificate validation

#### Step 8: Cleanup (After Validation)

Once everything is confirmed working for 7+ days:

```bash
cd source
terraform init
terraform plan -var="domain_name=example.com" -var="profile=source-prod"
terraform destroy -var="domain_name=example.com" -var="profile=source-prod"
```

## 🔧 Manual Operations

### Query Zone Information

```bash
# Source account
cd source
terraform init
terraform plan -var="domain_name=example.com" -var="profile=source-prod"

# Destination account
cd destination
terraform output
```

### Compare Zones

```bash
# Export both zones
aws route53 list-resource-record-sets \
  --profile source-prod \
  --hosted-zone-id <source-zone-id> \
  > source-records.json

aws route53 list-resource-record-sets \
  --profile dest-prod \
  --hosted-zone-id <dest-zone-id> \
  > dest-records.json

# Compare (excluding NS/SOA)
diff <(jq -S '.ResourceRecordSets | map(select(.Type != "NS" and .Type != "SOA"))' source-records.json) \
     <(jq -S '.ResourceRecordSets | map(select(.Type != "NS" and .Type != "SOA"))' dest-records.json)
```

### Test DNS Resolution

```bash
# Test against new nameservers directly
dig @<new-nameserver> example.com

# Test specific record types
dig A example.com
dig MX example.com
dig TXT example.com
```

## 🔒 Security Best Practices

1. **Least Privilege**: Use IAM roles with minimum required permissions
2. **Backup Everything**: Keep backups of all exported data
3. **Test First**: Use a test domain for your first migration
4. **Monitor Closely**: Watch logs during and after migration
5. **Gradual Rollback Plan**: Keep source zone active for rollback capability

## ⚠️ Important Notes

- **DO NOT** delete the source zone until fully validated (7+ days minimum)
- **NS record updates** can take 24-48 hours to propagate globally
- **TTL values** matter - records cache based on their TTL
- **Apex NS/SOA records** are zone-specific and cannot be migrated
- **DNSSEC**: If enabled, requires additional steps (not covered here)

## 🐛 Troubleshooting

### Records Not Resolving

```bash
# Check if NS records have propagated
dig NS example.com @8.8.8.8
dig NS example.com @1.1.1.1

# Check TTL values
dig example.com +noall +answer
```

### Migration Script Errors

```bash
# Verify AWS credentials
aws sts get-caller-identity --profile source-prod
aws sts get-caller-identity --profile dest-prod

# Check zone IDs
aws route53 list-hosted-zones --profile source-prod
aws route53 list-hosted-zones --profile dest-prod
```

### Record Conflicts

If records already exist in destination:
```bash
# Use UPSERT instead of CREATE in change-batch.json
# Edit the Action from "CREATE" to "UPSERT"
```

## 🔄 Rollback Procedure

If issues occur:

1. **Immediate Rollback** (within 48 hours):
   - Update NS records back to original nameservers at registrar
   - Wait for propagation
   - Original zone is still intact and active

2. **Post-Migration Issues** (after 48+ hours):
   - Identify problematic records
   - Update records in destination zone
   - No need to rollback NS records

## 📚 Additional Resources

- [AWS Route53 Documentation](https://docs.aws.amazon.com/route53/)
- [Terraform AWS Provider](https://registry.terraform.io/providers/hashicorp/aws/latest/docs)
- [DNS Propagation Checker](https://www.whatsmydns.net/)

## 📝 License

This project is provided as-is for AWS Route53 migration purposes.

## 🤝 Contributing

Feel free to submit issues or improvements!
