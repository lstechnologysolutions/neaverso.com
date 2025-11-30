#!/bin/bash

# Load environment variables from .env file if it exists
if [ -f .env ]; then
    echo "📄 Loading configuration from .env file..."
    export $(cat .env | grep -v '^#' | xargs)
else
    echo "⚠️  No .env file found. Using default values or edit this script."
fi

# Configuration - EDIT THESE VALUES OR USE .env FILE
DOMAIN_NAME="${DOMAIN_NAME:-yourdomain.com}"  # Your domain (e.g., redirect.example.com)
REGION="${AWS_REGION:-us-east-1}"             # AWS region
REDIRECT_TO="${REDIRECT_TO:-https://example.com}"  # Where to redirect to
AWS_PROFILE="${AWS_PROFILE:-default}"         # AWS CLI profile

# Derived values
BUCKET_NAME="${BUCKET_NAME:-$DOMAIN_NAME}"

echo "🚀 Deploying redirect splash screen to AWS S3 + Route53"
echo "=================================================="
echo "Domain: $DOMAIN_NAME"
echo "Bucket: $BUCKET_NAME"
echo "Region: $REGION"
echo "Redirect to: $REDIRECT_TO"
echo "AWS Profile: $AWS_PROFILE"
echo ""

# Step 1: Create S3 bucket
echo "📦 Creating S3 bucket..."
aws s3 mb s3://$BUCKET_NAME --region $REGION --profile $AWS_PROFILE 2>/dev/null || echo "Bucket already exists"

# Step 2: Enable static website hosting
echo "🌐 Enabling static website hosting..."
aws s3 website s3://$BUCKET_NAME \
    --index-document index.html \
    --error-document index.html \
    --profile $AWS_PROFILE

# Step 3: Update index.html with correct redirect URL
echo "✏️  Updating redirect URL in index.html..."
sed -i.bak "s|https://example.com|$REDIRECT_TO|g" index.html

# Step 4: Upload index.html
echo "⬆️  Uploading index.html..."
aws s3 cp index.html s3://$BUCKET_NAME/ \
    --content-type "text/html" \
    --cache-control "max-age=300" \
    --profile $AWS_PROFILE

# Step 5: Disable block public access FIRST
echo "🔧 Configuring public access settings..."
aws s3api put-public-access-block \
    --bucket $BUCKET_NAME \
    --public-access-block-configuration \
    "BlockPublicAcls=false,IgnorePublicAcls=false,BlockPublicPolicy=false,RestrictPublicBuckets=false" \
    --profile $AWS_PROFILE

# Step 6: Make bucket public
echo "🔓 Setting bucket policy for public access..."
cat > bucket-policy.json <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "PublicReadGetObject",
      "Effect": "Allow",
      "Principal": "*",
      "Action": "s3:GetObject",
      "Resource": "arn:aws:s3:::$BUCKET_NAME/*"
    }
  ]
}
EOF

aws s3api put-bucket-policy --bucket $BUCKET_NAME --policy file://bucket-policy.json --profile $AWS_PROFILE

# Step 7: Get hosted zone ID
echo "🔍 Finding Route53 hosted zone..."
HOSTED_ZONE_ID=$(aws route53 list-hosted-zones --query "HostedZones[?Name=='${DOMAIN_NAME}.'].Id" --output text --profile $AWS_PROFILE | cut -d'/' -f3)

if [ -z "$HOSTED_ZONE_ID" ]; then
    echo "⚠️  No hosted zone found for $DOMAIN_NAME"
    echo "Please create a hosted zone first or use the root domain's hosted zone"
    echo ""
    echo "To create a hosted zone:"
    echo "aws route53 create-hosted-zone --name $DOMAIN_NAME --caller-reference $(date +%s)"
else
    echo "✅ Found hosted zone: $HOSTED_ZONE_ID"
    
    # Step 8: Create Route53 record
    echo "📝 Creating Route53 A record..."
    
    # Get S3 website endpoint and hosted zone ID based on region
    # Note: us-east-2 uses dot notation, not dash
    if [ "$REGION" = "us-east-2" ]; then
        S3_WEBSITE_ENDPOINT="s3-website.us-east-2.amazonaws.com"
    else
        S3_WEBSITE_ENDPOINT="s3-website-${REGION}.amazonaws.com"
    fi
    
    # Map region to S3 website hosted zone ID
    case $REGION in
        us-east-1) S3_HOSTED_ZONE_ID="Z3AQBSTGFYJSTF" ;;
        us-east-2) S3_HOSTED_ZONE_ID="Z2O1EMRO9K5GLX" ;;
        us-west-1) S3_HOSTED_ZONE_ID="Z2F56UZL2M1ACD" ;;
        us-west-2) S3_HOSTED_ZONE_ID="Z3BJ6K6RIION7M" ;;
        eu-west-1) S3_HOSTED_ZONE_ID="Z1BKCTXD74EZPE" ;;
        eu-central-1) S3_HOSTED_ZONE_ID="Z21DNDUVLTQW6Q" ;;
        ap-southeast-1) S3_HOSTED_ZONE_ID="Z3O0J2DXBE1FTB" ;;
        ap-southeast-2) S3_HOSTED_ZONE_ID="Z1WCIGYICN2BYD" ;;
        ap-northeast-1) S3_HOSTED_ZONE_ID="Z2M4EHUR26P7ZW" ;;
        sa-east-1) S3_HOSTED_ZONE_ID="Z7KQH4QJS55SO" ;;
        *) S3_HOSTED_ZONE_ID="Z3AQBSTGFYJSTF" ;;
    esac
    
    cat > route53-change.json <<EOF
{
  "Changes": [
    {
      "Action": "UPSERT",
      "ResourceRecordSet": {
        "Name": "$DOMAIN_NAME",
        "Type": "A",
        "AliasTarget": {
          "HostedZoneId": "$S3_HOSTED_ZONE_ID",
          "DNSName": "$S3_WEBSITE_ENDPOINT",
          "EvaluateTargetHealth": false
        }
      }
    }
  ]
}
EOF

    aws route53 change-resource-record-sets \
        --hosted-zone-id $HOSTED_ZONE_ID \
        --change-batch file://route53-change.json \
        --profile $AWS_PROFILE
    
    echo "✅ Route53 record created!"
fi

# Cleanup
rm -f bucket-policy.json route53-change.json index.html.bak

echo ""
echo "✨ Deployment complete!"
echo "=================================================="
echo "S3 Website URL: http://$BUCKET_NAME.s3-website-$REGION.amazonaws.com"
echo "Custom Domain: http://$DOMAIN_NAME (may take a few minutes to propagate)"
echo ""
echo "Note: DNS propagation can take 5-60 minutes"
