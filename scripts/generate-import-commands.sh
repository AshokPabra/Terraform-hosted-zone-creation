#!/bin/bash
# ========================================
# Generate Terraform Import Commands
# ========================================
# This script generates the commands needed to import existing
# Route53 resources into Terraform state

set -euo pipefail

# Configuration
PROFILE="${1:-source-prod}"
OUTPUT_FILE="source/import-resources.sh"

echo "=========================================="
echo "Terraform Import Command Generator"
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

# Start building import commands file
cat > "$OUTPUT_FILE" << 'EOF'
#!/bin/bash
# ========================================
# Terraform Import Commands
# ========================================
# Auto-generated import commands for existing Route53 resources
# Run this script from the source/ directory

set -euo pipefail

echo "=========================================="
echo "Importing Route53 Resources"
echo "=========================================="
echo ""

cd "$(dirname "$0")"

# Check if terraform is initialized
if [ ! -d ".terraform" ]; then
    echo "❌ Error: Terraform not initialized"
    echo "Run: terraform init"
    exit 1
fi

TOTAL_IMPORTED=0
TOTAL_FAILED=0

EOF

echo "📝 Generating import commands..."
echo ""

# Process each zone
echo "$ZONES" | jq -r '.HostedZones[] | @base64' | while read -r zone_b64; do
    ZONE=$(echo "$zone_b64" | base64 -d)

    ZONE_ID=$(echo "$ZONE" | jq -r '.Id | split("/")[2]')
    ZONE_NAME=$(echo "$ZONE" | jq -r '.Name' | sed 's/\.$//')
    ZONE_KEY=$(echo "$ZONE_NAME" | sed 's/\./_/g')

    echo "  Processing zone: $ZONE_NAME (ID: $ZONE_ID)"

    # Import hosted zone
    cat >> "$OUTPUT_FILE" << IMPORTEOF
# ========================================
# Import Hosted Zone: $ZONE_NAME
# ========================================
echo "Importing hosted zone: $ZONE_NAME"
if terraform import 'aws_route53_zone.zones["$ZONE_KEY"]' "$ZONE_ID" 2>/dev/null; then
    echo "✅ Zone imported: $ZONE_NAME"
    TOTAL_IMPORTED=\$((TOTAL_IMPORTED + 1))
else
    echo "⚠️  Zone already imported or error: $ZONE_NAME"
fi
echo ""

IMPORTEOF

    # Get all records for this zone
    RECORDS=$(aws route53 list-resource-record-sets \
        --profile "$PROFILE" \
        --hosted-zone-id "$ZONE_ID" \
        --output json)

    # Import records (skip zone apex NS and SOA)
    echo "    Generating record import commands..."
    RECORD_COUNT=0
    echo "$RECORDS" | jq -c '.ResourceRecordSets[] | select(
        (.Type != "NS" and .Type != "SOA") or
        (.Name != "'"$ZONE_NAME."'")
    )' | while read -r record; do
        RECORD_NAME=$(echo "$record" | jq -r '.Name' | sed 's/\.$//')
        RECORD_TYPE=$(echo "$record" | jq -r '.Type')

        # Skip if no ResourceRecords (alias records not supported in this simple version)
        RECORD_VALUES=$(echo "$record" | jq -r '.ResourceRecords[]?.Value' 2>/dev/null | head -1 || echo "")
        if [ -z "$RECORD_VALUES" ]; then
            continue
        fi

        # Create record key
        RECORD_KEY="${ZONE_KEY}-${RECORD_NAME}-${RECORD_TYPE}"

        # Import command - Route53 record import format is: ZONE_ID_RECORDNAME_TYPE
        cat >> "$OUTPUT_FILE" << RECORDEOF
if terraform import 'aws_route53_record.records["$RECORD_KEY"]' "${ZONE_ID}_${RECORD_NAME}_${RECORD_TYPE}" 2>/dev/null; then
    echo "✅ Imported: $RECORD_NAME ($RECORD_TYPE)"
    TOTAL_IMPORTED=\$((TOTAL_IMPORTED + 1))
else
    echo "⚠️  Skipped: $RECORD_NAME ($RECORD_TYPE)"
    TOTAL_FAILED=\$((TOTAL_FAILED + 1))
fi
RECORDEOF

        RECORD_COUNT=$((RECORD_COUNT + 1))
    done

    echo "    Generated $RECORD_COUNT record import commands"

    cat >> "$OUTPUT_FILE" << SECTIONEOF
echo ""

SECTIONEOF
done

cat >> "$OUTPUT_FILE" << 'FOOTEREOF'

echo "=========================================="
echo "Import Summary"
echo "=========================================="
echo "Total resources imported: $TOTAL_IMPORTED"
echo "Total resources skipped: $TOTAL_FAILED"
echo ""
echo "Next steps:"
echo "1. Run: terraform plan"
echo "2. Review the plan (should show minimal or no changes)"
echo "3. If there are unexpected changes, review terraform.tfvars"
echo ""
FOOTEREOF

chmod +x "$OUTPUT_FILE"

echo ""
echo "=========================================="
echo "✅ Import commands generated!"
echo "=========================================="
echo "Output file: $OUTPUT_FILE"
echo "Total zones: $ZONE_COUNT"
echo ""
echo "To import resources:"
echo "  cd source"
echo "  ./import-resources.sh"
echo ""
