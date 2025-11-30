# S3 Redirect Splash Screen

Beautiful animated splash screen that redirects to another domain, hosted on AWS S3 with Route53.

## Quick Deploy

### 1. Prerequisites
- AWS CLI installed and configured (`aws configure`)
- A domain managed in Route53 (or create one)

### 2. Configure
Copy `.env.example` to `.env` and edit:
```bash
cp .env.example .env
nano .env  # or use your favorite editor
```

Set these values in `.env`:
```bash
AWS_REGION=us-east-1
DOMAIN_NAME=redirect.yourdomain.com
REDIRECT_TO=https://example.com
```

### 3. Deploy
```bash
chmod +x deploy.sh
./deploy.sh
```

That's it! Your redirect page will be live at your domain in a few minutes.

## Manual Setup (Alternative)

If you prefer manual setup:

### Step 1: Create S3 Bucket
```bash
aws s3 mb s3://your-domain.com --region us-east-1
```

### Step 2: Enable Static Website Hosting
```bash
aws s3 website s3://your-domain.com \
    --index-document index.html
```

### Step 3: Upload File
```bash
aws s3 cp index.html s3://your-domain.com/ --acl public-read
```

### Step 4: Make Bucket Public
Create `policy.json`:
```json
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": "*",
    "Action": "s3:GetObject",
    "Resource": "arn:aws:s3:::your-domain.com/*"
  }]
}
```

Apply policy:
```bash
aws s3api put-bucket-policy --bucket your-domain.com --policy file://policy.json
```

### Step 5: Configure Route53
1. Go to Route53 console
2. Select your hosted zone
3. Create A record:
   - Name: your subdomain
   - Type: A - IPv4 address
   - Alias: Yes
   - Alias Target: Select your S3 website endpoint

## Customization

### Change Redirect URL
Edit `index.html` and replace `https://example.com` in:
- Line 7: `<meta http-equiv="refresh">`
- Line 139: `window.location.href`

### Change Redirect Delay
Modify the `3` in both places (3 seconds default):
- Line 7: `content="3;url=..."`
- Line 139: `setTimeout(..., 3000)`

### Customize Colors
Edit the gradient in `index.html` line 18:
```css
background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
```

Try these color combos:
- Blue to Purple: `#667eea 0%, #764ba2 100%`
- Orange to Pink: `#f093fb 0%, #f5576c 100%`
- Green to Blue: `#4facfe 0%, #00f2fe 100%`
- Dark: `#232526 0%, #414345 100%`

## Troubleshooting

### Bucket name conflicts
S3 bucket names must be globally unique. If your domain name is taken, use a prefix:
```bash
BUCKET_NAME="redirect-$DOMAIN_NAME"
```

### Route53 hosted zone not found
Create a hosted zone first:
```bash
aws route53 create-hosted-zone --name yourdomain.com --caller-reference $(date +%s)
```

### DNS not resolving
- Wait 5-60 minutes for DNS propagation
- Check nameservers match Route53 NS records
- Test with: `dig your-domain.com`

## Cost
- S3: ~$0.023 per GB stored + $0.004 per 10,000 requests
- Route53: $0.50/month per hosted zone + $0.40 per million queries
- Total: Usually under $1/month for low traffic

## Files
- `index.html` - The splash screen
- `deploy.sh` - Automated deployment script
- `README.md` - This file
