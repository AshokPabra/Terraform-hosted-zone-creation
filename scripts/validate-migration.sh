#!/bin/bash
set -e

# Validate Route53 hosted zone migration
# Usage: ./validate-migration.sh <domain-name>

if [ "$#" -ne 1 ]; then
    echo "Usage: $0 <domain-name>"
    echo "Example: $0 example.com"
    exit 1
fi

DOMAIN_NAME=$1

# Remove trailing dot if present
DOMAIN_NAME="${DOMAIN_NAME%.}"

echo "=========================================="
echo "Route53 Migration Validation"
echo "=========================================="
echo "Domain: $DOMAIN_NAME"
echo ""

# Check if dig is installed
if ! command -v dig &> /dev/null; then
    echo "WARNING: 'dig' command not found. Installing dnsutils..."
    echo "Run: sudo apt-get install dnsutils (Ubuntu/Debian)"
    echo "     sudo yum install bind-utils (RHEL/CentOS)"
    exit 1
fi

echo "1. Checking NS records..."
echo "----------------------------------------"
NS_RECORDS=$(dig +short NS "$DOMAIN_NAME" @8.8.8.8)
if [ -z "$NS_RECORDS" ]; then
    echo "ERROR: No NS records found"
    exit 1
fi
echo "$NS_RECORDS"
echo ""

echo "2. Checking SOA record..."
echo "----------------------------------------"
SOA_RECORD=$(dig +short SOA "$DOMAIN_NAME" @8.8.8.8)
if [ -z "$SOA_RECORD" ]; then
    echo "ERROR: No SOA record found"
    exit 1
fi
echo "$SOA_RECORD"
echo ""

echo "3. Testing common records..."
echo "----------------------------------------"

# Test A record (apex)
echo "Testing A record for apex domain..."
A_RECORD=$(dig +short A "$DOMAIN_NAME" @8.8.8.8)
if [ -n "$A_RECORD" ]; then
    echo "  $DOMAIN_NAME → $A_RECORD"
else
    echo "  No A record found (this might be expected)"
fi

# Test www
echo "Testing www subdomain..."
WWW_RECORD=$(dig +short A "www.$DOMAIN_NAME" @8.8.8.8)
if [ -n "$WWW_RECORD" ]; then
    echo "  www.$DOMAIN_NAME → $WWW_RECORD"
else
    WWW_CNAME=$(dig +short CNAME "www.$DOMAIN_NAME" @8.8.8.8)
    if [ -n "$WWW_CNAME" ]; then
        echo "  www.$DOMAIN_NAME → $WWW_CNAME (CNAME)"
    else
        echo "  No www record found (this might be expected)"
    fi
fi

# Test MX records
echo "Testing MX records..."
MX_RECORDS=$(dig +short MX "$DOMAIN_NAME" @8.8.8.8)
if [ -n "$MX_RECORDS" ]; then
    echo "$MX_RECORDS" | while read -r line; do
        echo "  $line"
    done
else
    echo "  No MX records found (this might be expected)"
fi

# Test TXT records
echo "Testing TXT records..."
TXT_RECORDS=$(dig +short TXT "$DOMAIN_NAME" @8.8.8.8)
if [ -n "$TXT_RECORDS" ]; then
    echo "$TXT_RECORDS" | while read -r line; do
        echo "  $line"
    done
else
    echo "  No TXT records found (this might be expected)"
fi

echo ""
echo "4. DNS propagation check..."
echo "----------------------------------------"
echo "Checking multiple DNS servers..."

SERVERS=("8.8.8.8" "1.1.1.1" "208.67.222.222")
CONSISTENT=true

FIRST_NS=""
for SERVER in "${SERVERS[@]}"; do
    NS=$(dig +short NS "$DOMAIN_NAME" @"$SERVER" | head -n1)
    echo "  $SERVER: $NS"

    if [ -z "$FIRST_NS" ]; then
        FIRST_NS="$NS"
    elif [ "$NS" != "$FIRST_NS" ]; then
        CONSISTENT=false
    fi
done

echo ""
if [ "$CONSISTENT" = true ]; then
    echo "✓ DNS appears consistent across major resolvers"
else
    echo "⚠ DNS responses differ across resolvers (propagation may still be in progress)"
fi

echo ""
echo "=========================================="
echo "Validation Summary"
echo "=========================================="
echo "✓ NS records found"
echo "✓ SOA record found"
echo "✓ DNS resolution working"
echo ""
echo "Additional checks to perform:"
echo "  1. Test all critical subdomains"
echo "  2. Verify application connectivity"
echo "  3. Check SSL/TLS certificates"
echo "  4. Monitor logs for DNS-related errors"
echo "  5. Test email delivery (if using MX records)"
echo ""
echo "Keep the source zone active for 7+ days before cleanup"
echo "=========================================="
