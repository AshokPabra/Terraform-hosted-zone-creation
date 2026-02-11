#!/bin/bash
set -e

# Export Route53 hosted zone records from source account
# Usage: ./export-zone.sh <source-profile> <domain-name>

if [ "$#" -ne 2 ]; then
    echo "Usage: $0 <source-profile> <domain-name>"
    echo "Example: $0 source-prod example.com"
    exit 1
fi

SOURCE_PROFILE=$1
DOMAIN_NAME=$2

# Ensure domain name ends with a dot for Route53
if [[ ! "$DOMAIN_NAME" =~ \.$ ]]; then
    DOMAIN_NAME="${DOMAIN_NAME}."
fi

echo "=========================================="
echo "Route53 Zone Export"
echo "=========================================="
echo "Source Profile: $SOURCE_PROFILE"
echo "Domain Name: $DOMAIN_NAME"
echo ""

# Get the hosted zone ID
echo "Finding hosted zone..."
ZONE_ID=$(aws route53 list-hosted-zones-by-name \
    --profile "$SOURCE_PROFILE" \
    --dns-name "$DOMAIN_NAME" \
    --query "HostedZones[0].Id" \
    --output text | cut -d'/' -f3)

if [ -z "$ZONE_ID" ] || [ "$ZONE_ID" == "None" ]; then
    echo "ERROR: Could not find hosted zone for $DOMAIN_NAME"
    exit 1
fi

echo "Found Zone ID: $ZONE_ID"

# Export zone details
echo "Exporting zone configuration..."
aws route53 get-hosted-zone \
    --profile "$SOURCE_PROFILE" \
    --id "$ZONE_ID" \
    > source-zone-export.json

# Export all records
echo "Exporting DNS records..."
aws route53 list-resource-record-sets \
    --profile "$SOURCE_PROFILE" \
    --hosted-zone-id "$ZONE_ID" \
    > records-backup.json

RECORD_COUNT=$(jq '.ResourceRecordSets | length' records-backup.json)

echo ""
echo "=========================================="
echo "Export Complete!"
echo "=========================================="
echo "Zone ID: $ZONE_ID"
echo "Total Records: $RECORD_COUNT"
echo ""
echo "Files created:"
echo "  - source-zone-export.json (zone metadata)"
echo "  - records-backup.json (all DNS records)"
echo ""
echo "Next step: Review the exported files, then create the destination zone"
echo "  cd destination"
echo "  terraform init"
echo "  terraform apply -var=\"domain_name=${DOMAIN_NAME%.}\" -var=\"profile=<dest-profile>\""
echo "=========================================="
