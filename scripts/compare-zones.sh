#!/bin/bash
set -e

# Compare DNS records between source and destination zones
# Usage: ./compare-zones.sh <source-profile> <dest-profile> <domain-name>

if [ "$#" -ne 3 ]; then
    echo "Usage: $0 <source-profile> <dest-profile> <domain-name>"
    echo "Example: $0 source-prod dest-prod example.com"
    exit 1
fi

SOURCE_PROFILE=$1
DEST_PROFILE=$2
DOMAIN_NAME=$3

# Ensure domain name ends with a dot for Route53
if [[ ! "$DOMAIN_NAME" =~ \.$ ]]; then
    DOMAIN_NAME="${DOMAIN_NAME}."
fi

echo "=========================================="
echo "Route53 Zone Comparison"
echo "=========================================="
echo "Source Profile: $SOURCE_PROFILE"
echo "Destination Profile: $DEST_PROFILE"
echo "Domain Name: $DOMAIN_NAME"
echo ""

# Get source zone ID
echo "Finding source hosted zone..."
SOURCE_ZONE_ID=$(aws route53 list-hosted-zones-by-name \
    --profile "$SOURCE_PROFILE" \
    --dns-name "$DOMAIN_NAME" \
    --query "HostedZones[0].Id" \
    --output text | cut -d'/' -f3)

# Get destination zone ID
echo "Finding destination hosted zone..."
DEST_ZONE_ID=$(aws route53 list-hosted-zones-by-name \
    --profile "$DEST_PROFILE" \
    --dns-name "$DOMAIN_NAME" \
    --query "HostedZones[0].Id" \
    --output text | cut -d'/' -f3)

if [ -z "$SOURCE_ZONE_ID" ] || [ "$SOURCE_ZONE_ID" == "None" ]; then
    echo "ERROR: Could not find source hosted zone"
    exit 1
fi

if [ -z "$DEST_ZONE_ID" ] || [ "$DEST_ZONE_ID" == "None" ]; then
    echo "ERROR: Could not find destination hosted zone"
    exit 1
fi

echo "Source Zone ID: $SOURCE_ZONE_ID"
echo "Destination Zone ID: $DEST_ZONE_ID"
echo ""

# Export records from both zones
echo "Exporting records from source zone..."
aws route53 list-resource-record-sets \
    --profile "$SOURCE_PROFILE" \
    --hosted-zone-id "$SOURCE_ZONE_ID" \
    > source-records-compare.json

echo "Exporting records from destination zone..."
aws route53 list-resource-record-sets \
    --profile "$DEST_PROFILE" \
    --hosted-zone-id "$DEST_ZONE_ID" \
    > dest-records-compare.json

# Count records
SOURCE_COUNT=$(jq '.ResourceRecordSets | length' source-records-compare.json)
DEST_COUNT=$(jq '.ResourceRecordSets | length' dest-records-compare.json)

echo "Record counts:"
echo "  Source: $SOURCE_COUNT records"
echo "  Destination: $DEST_COUNT records"
echo ""

# Group by type
echo "Records by type:"
echo "----------------------------------------"
echo "Source Zone:"
jq -r '.ResourceRecordSets | group_by(.Type) | map("  \(.[0].Type): \(length) records") | .[]' source-records-compare.json

echo ""
echo "Destination Zone:"
jq -r '.ResourceRecordSets | group_by(.Type) | map("  \(.[0].Type): \(length) records") | .[]' dest-records-compare.json

echo ""
echo "Comparing records (excluding zone-specific NS/SOA)..."
echo "----------------------------------------"

# Extract and sort records for comparison (excluding apex NS and SOA)
jq --arg domain "$DOMAIN_NAME" -S '
.ResourceRecordSets
| map(select(((.Name == $domain) and (.Type == "NS" or .Type == "SOA")) | not))
| sort_by(.Name, .Type)
| map({Name, Type, TTL, ResourceRecords})
' source-records-compare.json > source-filtered.json

jq --arg domain "$DOMAIN_NAME" -S '
.ResourceRecordSets
| map(select(((.Name == $domain) and (.Type == "NS" or .Type == "SOA")) | not))
| sort_by(.Name, .Type)
| map({Name, Type, TTL, ResourceRecords})
' dest-records-compare.json > dest-filtered.json

# Compare
if diff -q source-filtered.json dest-filtered.json > /dev/null 2>&1; then
    echo "✓ Zones match perfectly!"
    echo ""
    FILTERED_COUNT=$(jq 'length' source-filtered.json)
    echo "Total matching records (excluding apex NS/SOA): $FILTERED_COUNT"
else
    echo "⚠ Differences found:"
    echo ""
    diff -u source-filtered.json dest-filtered.json || true
    echo ""
    echo "Records only in source:"
    comm -23 <(jq -r '.[] | "\(.Name) \(.Type)"' source-filtered.json | sort) \
             <(jq -r '.[] | "\(.Name) \(.Type)"' dest-filtered.json | sort)

    echo ""
    echo "Records only in destination:"
    comm -13 <(jq -r '.[] | "\(.Name) \(.Type)"' source-filtered.json | sort) \
             <(jq -r '.[] | "\(.Name) \(.Type)"' dest-filtered.json | sort)
fi

echo ""
echo "=========================================="
echo "Comparison Complete"
echo "=========================================="
echo "Files created:"
echo "  - source-records-compare.json"
echo "  - dest-records-compare.json"
echo "  - source-filtered.json"
echo "  - dest-filtered.json"
echo "=========================================="

# Cleanup temporary files
rm -f source-filtered.json dest-filtered.json
