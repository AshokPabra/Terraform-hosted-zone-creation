#!/bin/bash
set -e

# Migrate DNS records from source to destination hosted zone
# Usage: ./migrate-records.sh <source-profile> <dest-profile> <domain-name>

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
echo "Route53 Record Migration"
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

# Export records if not already done
if [ ! -f "records-backup.json" ]; then
    echo "Exporting records from source zone..."
    aws route53 list-resource-record-sets \
        --profile "$SOURCE_PROFILE" \
        --hosted-zone-id "$SOURCE_ZONE_ID" \
        > records-backup.json
fi

# Create a filtered list (exclude NS and SOA for the apex)
echo "Preparing records for migration..."
jq --arg domain "$DOMAIN_NAME" '
.ResourceRecordSets | map(
    select(
        # Exclude apex NS and SOA records (these are zone-specific)
        not ((.Name == $domain) and (.Type == "NS" or .Type == "SOA"))
    )
)' records-backup.json > records-to-migrate.json

TOTAL_RECORDS=$(jq 'length' records-to-migrate.json)
echo "Records to migrate: $TOTAL_RECORDS"
echo ""

# Create change batch
echo "Creating change batch..."
jq '{
    Changes: [
        .[] | {
            Action: "CREATE",
            ResourceRecordSet: .
        }
    ]
}' records-to-migrate.json > change-batch.json

# Apply changes in batches (Route53 limit is 1000 changes per batch)
echo "Migrating records to destination zone..."
CHANGE_ID=$(aws route53 change-resource-record-sets \
    --profile "$DEST_PROFILE" \
    --hosted-zone-id "$DEST_ZONE_ID" \
    --change-batch file://change-batch.json \
    --query "ChangeInfo.Id" \
    --output text)

echo "Change submitted: $CHANGE_ID"
echo ""
echo "Waiting for changes to propagate..."
aws route53 wait resource-record-sets-changed \
    --profile "$DEST_PROFILE" \
    --id "$CHANGE_ID"

echo ""
echo "=========================================="
echo "Migration Complete!"
echo "=========================================="
echo "Migrated $TOTAL_RECORDS records to destination zone"
echo ""
echo "Next steps:"
echo "  1. Run validation: ./scripts/validate-migration.sh $DOMAIN_NAME"
echo "  2. Test your applications thoroughly"
echo "  3. Monitor for 7+ days before removing source zone"
echo "=========================================="
