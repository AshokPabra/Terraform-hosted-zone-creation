#!/bin/bash
# ========================================
# Generate terraform.tfvars from existing Route53 configuration
# ========================================
# This script exports existing Route53 zones and records into
# Terraform variable format for importing into state.

set -euo pipefail

# Configuration
PROFILE="${1:-source-prod}"
OUTPUT_FILE="${2:-source/terraform.tfvars.generated}"

echo "=========================================="
echo "Route53 Configuration Exporter"
echo "=========================================="
echo "AWS Profile: $PROFILE"
echo "Output File: $OUTPUT_FILE"
echo ""

# Check AWS CLI access
if ! aws sts get-caller-identity --profile "$PROFILE" >/dev/null 2>&1; then
    echo "❌ Error: Cannot access AWS with profile '$PROFILE'"
    exit 1
fi

echo "✅ AWS access verified"
echo ""

# Fetch hosted zones
echo "📋 Fetching hosted zones..."
ZONES=$(aws route53 list-hosted-zones --profile "$PROFILE" --output json)
ZONE_COUNT=$(echo "$ZONES" | jq '.HostedZones | length')
echo "Found $ZONE_COUNT hosted zones"
echo ""

# Start building tfvars file
cat > "$OUTPUT_FILE" << 'EOF'
# ========================================
# Auto-generated Terraform Variables
# ========================================
# Generated from existing Route53 configuration
# You can modify this file and apply changes through Terraform

profile     = "source-prod"
region      = "ap-south-1"
environment = "production"

# ========================================
# Hosted Zones
# ========================================
hosted_zones = {
EOF

# Process each zone
echo "$ZONES" | jq -r '.HostedZones[] | @base64' | while read -r zone_b64; do
    ZONE=$(echo "$zone_b64" | base64 -d)

    ZONE_ID=$(echo "$ZONE" | jq -r '.Id | split("/")[2]')
    ZONE_NAME=$(echo "$ZONE" | jq -r '.Name' | sed 's/\.$//')  # Remove trailing dot
    ZONE_COMMENT=$(echo "$ZONE" | jq -r '.Config.Comment // "Managed by Terraform"')

    echo "  Processing: $ZONE_NAME"

    # Get zone tags
    TAGS=$(aws route53 list-tags-for-resource \
        --profile "$PROFILE" \
        --resource-type hostedzone \
        --resource-id "$ZONE_ID" \
        --output json 2>/dev/null || echo '{"Tags":[]}')

    # Create zone key (replace dots with underscores)
    ZONE_KEY=$(echo "$ZONE_NAME" | sed 's/\./_/g')

    cat >> "$OUTPUT_FILE" << ZONEEOF
  "$ZONE_KEY" = {
    name    = "$ZONE_NAME"
    comment = "$ZONE_COMMENT"
    tags    = {
ZONEEOF

    # Add tags if any exist
    echo "$TAGS" | jq -r '.Tags[] | "      \"\(.Key)\" = \"\(.Value)\""' >> "$OUTPUT_FILE" || true

    cat >> "$OUTPUT_FILE" << ZONEEOF
    }
  }
ZONEEOF
done

cat >> "$OUTPUT_FILE" << 'EOF'
}

# ========================================
# DNS Records
# ========================================
dns_records = {
EOF

# Process records for each zone
echo ""
echo "📝 Fetching DNS records..."
echo "$ZONES" | jq -r '.HostedZones[] | @base64' | while read -r zone_b64; do
    ZONE=$(echo "$zone_b64" | base64 -d)

    ZONE_ID=$(echo "$ZONE" | jq -r '.Id | split("/")[2]')
    ZONE_NAME=$(echo "$ZONE" | jq -r '.Name' | sed 's/\.$//')
    ZONE_KEY=$(echo "$ZONE_NAME" | sed 's/\./_/g')

    echo "  Fetching records for: $ZONE_NAME"

    # Get all records for this zone
    RECORDS=$(aws route53 list-resource-record-sets \
        --profile "$PROFILE" \
        --hosted-zone-id "$ZONE_ID" \
        --output json)

    # Count records (excluding zone apex NS and SOA)
    RECORD_COUNT=$(echo "$RECORDS" | jq '[.ResourceRecordSets[] | select(
        (.Type != "NS" and .Type != "SOA") or
        (.Name != "'"$ZONE_NAME."'")
    )] | length')

    echo "    Found $RECORD_COUNT manageable records"

    cat >> "$OUTPUT_FILE" << RECORDSEOF
  "$ZONE_KEY" = [
RECORDSEOF

    # Process each record (skip zone apex NS and SOA)
    echo "$RECORDS" | jq -c '.ResourceRecordSets[] | select(
        (.Type != "NS" and .Type != "SOA") or
        (.Name != "'"$ZONE_NAME."'")
    )' | while read -r record; do
        RECORD_NAME=$(echo "$record" | jq -r '.Name' | sed 's/\.$//')
        RECORD_TYPE=$(echo "$record" | jq -r '.Type')
        RECORD_TTL=$(echo "$record" | jq -r '.TTL // 300')

        # Get record values
        RECORD_VALUES=$(echo "$record" | jq -r '.ResourceRecords[]?.Value' | jq -R -s -c 'split("\n") | map(select(length > 0))')

        # Skip if no values (might be alias record)
        if [ "$RECORD_VALUES" == "[]" ]; then
            continue
        fi

        cat >> "$OUTPUT_FILE" << VALUEEOF
    {
      name    = "$RECORD_NAME"
      type    = "$RECORD_TYPE"
      ttl     = $RECORD_TTL
      records = $RECORD_VALUES
    },
VALUEEOF
    done

    cat >> "$OUTPUT_FILE" << RECORDSEOF
  ]
RECORDSEOF
done

cat >> "$OUTPUT_FILE" << 'EOF'
}
EOF

echo ""
echo "=========================================="
echo "✅ Configuration exported successfully!"
echo "=========================================="
echo "Output file: $OUTPUT_FILE"
echo ""
echo "Next steps:"
echo "1. Review the generated file"
echo "2. Copy to source/terraform.tfvars"
echo "3. Run: cd source && terraform plan"
echo "4. Import existing resources (see import commands below)"
echo ""
echo "Import commands will be generated separately."
