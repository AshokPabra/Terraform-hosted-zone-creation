#!/bin/bash
# ========================================
# Setup Terraform Backend (S3 + DynamoDB)
# ========================================
# Creates S3 bucket and DynamoDB table for Terraform state management

set -euo pipefail

# Configuration
PROFILE="${1:-source-prod}"
REGION="${2:-ap-south-1}"

echo "=========================================="
echo "Terraform Backend Setup"
echo "=========================================="
echo "AWS Profile: $PROFILE"
echo "Region: $REGION"
echo ""

# Get AWS account ID
echo "🔍 Getting AWS account information..."
ACCOUNT_ID=$(aws sts get-caller-identity --profile "$PROFILE" --query Account --output text)
echo "Account ID: $ACCOUNT_ID"
echo ""

# Configuration
BUCKET_NAME="route53-terraform-state-${ACCOUNT_ID}"
TABLE_NAME="route53-terraform-state-lock"

echo "📦 S3 Bucket: $BUCKET_NAME"
echo "🔒 DynamoDB Table: $TABLE_NAME"
echo ""

# Check if bucket exists
echo "Checking if S3 bucket exists..."
if aws s3api head-bucket --bucket "$BUCKET_NAME" --profile "$PROFILE" 2>/dev/null; then
    echo "✅ S3 bucket already exists: $BUCKET_NAME"
else
    echo "📦 Creating S3 bucket: $BUCKET_NAME"

    # Create bucket with region-specific configuration
    if [ "$REGION" = "us-east-1" ]; then
        aws s3api create-bucket \
            --bucket "$BUCKET_NAME" \
            --profile "$PROFILE" \
            --region "$REGION"
    else
        aws s3api create-bucket \
            --bucket "$BUCKET_NAME" \
            --profile "$PROFILE" \
            --region "$REGION" \
            --create-bucket-configuration LocationConstraint="$REGION"
    fi

    echo "✅ S3 bucket created"

    # Enable versioning
    echo "🔄 Enabling versioning..."
    aws s3api put-bucket-versioning \
        --bucket "$BUCKET_NAME" \
        --profile "$PROFILE" \
        --versioning-configuration Status=Enabled
    echo "✅ Versioning enabled"

    # Enable encryption
    echo "🔐 Enabling encryption..."
    aws s3api put-bucket-encryption \
        --bucket "$BUCKET_NAME" \
        --profile "$PROFILE" \
        --server-side-encryption-configuration '{
            "Rules": [{
                "ApplyServerSideEncryptionByDefault": {
                    "SSEAlgorithm": "AES256"
                }
            }]
        }'
    echo "✅ Encryption enabled"

    # Block public access
    echo "🔒 Blocking public access..."
    aws s3api put-public-access-block \
        --bucket "$BUCKET_NAME" \
        --profile "$PROFILE" \
        --public-access-block-configuration \
            BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
    echo "✅ Public access blocked"

    # Enable lifecycle policy for old versions
    echo "♻️  Setting lifecycle policy..."
    aws s3api put-bucket-lifecycle-configuration \
        --bucket "$BUCKET_NAME" \
        --profile "$PROFILE" \
        --lifecycle-configuration '{
            "Rules": [{
                "Id": "DeleteOldVersions",
                "Status": "Enabled",
                "NoncurrentVersionExpiration": {
                    "NoncurrentDays": 90
                }
            }]
        }'
    echo "✅ Lifecycle policy set"
fi

echo ""

# Check if DynamoDB table exists
echo "Checking if DynamoDB table exists..."
if aws dynamodb describe-table --table-name "$TABLE_NAME" --profile "$PROFILE" --region "$REGION" 2>/dev/null >/dev/null; then
    echo "✅ DynamoDB table already exists: $TABLE_NAME"
else
    echo "🔒 Creating DynamoDB table: $TABLE_NAME"

    aws dynamodb create-table \
        --table-name "$TABLE_NAME" \
        --profile "$PROFILE" \
        --region "$REGION" \
        --attribute-definitions AttributeName=LockID,AttributeType=S \
        --key-schema AttributeName=LockID,KeyType=HASH \
        --billing-mode PAY_PER_REQUEST \
        --tags Key=Purpose,Value=TerraformStateLock Key=Project,Value=Route53Management

    echo "⏳ Waiting for table to be active..."
    aws dynamodb wait table-exists \
        --table-name "$TABLE_NAME" \
        --profile "$PROFILE" \
        --region "$REGION"

    echo "✅ DynamoDB table created"
fi

echo ""
echo "=========================================="
echo "✅ Backend Setup Complete!"
echo "=========================================="
echo ""
echo "Configuration:"
echo "  S3 Bucket: $BUCKET_NAME"
echo "  DynamoDB Table: $TABLE_NAME"
echo "  Region: $REGION"
echo ""
echo "Next steps:"
echo "1. Update source/backend.tf with the following configuration:"
echo ""
cat << BACKENDEOF
terraform {
  backend "s3" {
    bucket         = "$BUCKET_NAME"
    key            = "source/terraform.tfstate"
    region         = "$REGION"
    profile        = "$PROFILE"
    encrypt        = true
    dynamodb_table = "$TABLE_NAME"
  }
}
BACKENDEOF
echo ""
echo "2. Run: cd source && terraform init -migrate-state"
echo "3. Confirm state migration when prompted"
echo ""
