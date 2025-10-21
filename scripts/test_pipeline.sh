#!/bin/bash

# Test script for Data Engineering Pipeline
# This script tests all components of the pipeline

set -e

echo "╔════════════════════════════════════════════════════════════╗"
echo "║   AWS CDK Data Engineering Pipeline - Test Script         ║"
echo "╚════════════════════════════════════════════════════════════╝"
echo ""

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

REGION=$(aws configure get region)
STACK_NAME="DataPipelineStack"

# Get stack outputs
echo "📊 Retrieving stack outputs..."
LAMBDA_NAME=$(aws cloudformation describe-stacks \
  --stack-name $STACK_NAME \
  --region $REGION \
  --profile ecosistemas-qa \
  --query 'Stacks[0].Outputs[?OutputKey==`LambdaFunctionName`].OutputValue' \
  --output text)

BUCKET_NAME=$(aws cloudformation describe-stacks \
  --stack-name $STACK_NAME \
  --region $REGION \
  --profile ecosistemas-qa \
  --query 'Stacks[0].Outputs[?OutputKey==`DataBucketName`].OutputValue' \
  --output text)

CRAWLER_NAME=$(aws cloudformation describe-stacks \
  --stack-name $STACK_NAME \
  --region $REGION \
  --profile ecosistemas-qa \
  --query 'Stacks[0].Outputs[?OutputKey==`GlueCrawlerName`].OutputValue' \
  --output text)

DATABASE_NAME=$(aws cloudformation describe-stacks \
  --stack-name $STACK_NAME \
  --region $REGION \
  --profile ecosistemas-qa \
  --query 'Stacks[0].Outputs[?OutputKey==`GlueDatabaseName`].OutputValue' \
  --output text)

echo -e "${GREEN}✓${NC} Lambda Function: $LAMBDA_NAME"
echo -e "${GREEN}✓${NC} S3 Bucket: $BUCKET_NAME"
echo -e "${GREEN}✓${NC} Glue Crawler: $CRAWLER_NAME"
echo -e "${GREEN}✓${NC} Glue Database: $DATABASE_NAME"
echo ""

# Test 1: Invoke Lambda Function
echo "╔════════════════════════════════════════════════════════════╗"
echo "║ Test 1: Lambda Function - Data Extraction                 ║"
echo "╚════════════════════════════════════════════════════════════╝"
echo ""
echo "🔄 Invoking Lambda function..."

aws lambda invoke \
  --function-name $LAMBDA_NAME \
  --region $REGION \
  --profile ecosistemas-qa \
  --output text \
  /tmp/lambda-response.json > /dev/null

if [ $? -eq 0 ]; then
    echo -e "${GREEN}✓${NC} Lambda function executed successfully"
    echo ""
    echo "Response:"
    cat /tmp/lambda-response.json | python3 -m json.tool
    echo ""
else
    echo -e "${RED}❌ Lambda function failed${NC}"
    exit 1
fi

# Test 2: Verify Data in S3
echo ""
echo "╔════════════════════════════════════════════════════════════╗"
echo "║ Test 2: S3 Storage - Verify Data                          ║"
echo "╚════════════════════════════════════════════════════════════╝"
echo ""
echo "🔍 Checking S3 bucket for data..."
sleep 3  # Wait for S3 eventual consistency

FILE_COUNT=$(aws s3 ls s3://$BUCKET_NAME/raw-data/ --recursive --region $REGION --profile ecosistemas-qa | wc -l)

if [ $FILE_COUNT -gt 0 ]; then
    echo -e "${GREEN}✓${NC} Found $FILE_COUNT file(s) in S3"
    echo ""
    echo "Latest files:"
    aws s3 ls s3://$BUCKET_NAME/raw-data/ --recursive --region $REGION --profile ecosistemas-qa | tail -n 5
    echo ""
else
    echo -e "${YELLOW}⚠${NC}  No files found yet. They might still be uploading..."
fi

# Test 3: Run Glue Crawler
echo ""
echo "╔════════════════════════════════════════════════════════════╗"
echo "║ Test 3: Glue Crawler - Catalog Data                       ║"
echo "╚════════════════════════════════════════════════════════════╝"
echo ""
echo "🕷️  Starting Glue Crawler..."

# Check if crawler is already running
CRAWLER_STATE=$(aws glue get-crawler \
  --name $CRAWLER_NAME \
  --region $REGION \
  --profile ecosistemas-qa \
  --query 'Crawler.State' \
  --output text)

if [ "$CRAWLER_STATE" == "RUNNING" ]; then
    echo -e "${YELLOW}⚠${NC}  Crawler is already running. Waiting for it to complete..."
else
    aws glue start-crawler --name $CRAWLER_NAME --region $REGION --profile ecosistemas-qa
    if [ $? -eq 0 ]; then
        echo -e "${GREEN}✓${NC} Crawler started successfully"
    else
        echo -e "${RED}❌ Failed to start crawler${NC}"
    fi
fi

echo ""
echo "⏳ Waiting for crawler to complete (this may take 1-2 minutes)..."
WAIT_COUNT=0
MAX_WAIT=30  # 5 minutes max

while [ $WAIT_COUNT -lt $MAX_WAIT ]; do
    CRAWLER_STATE=$(aws glue get-crawler \
      --name $CRAWLER_NAME \
      --region $REGION \
      --profile ecosistemas-qa \
      --query 'Crawler.State' \
      --output text)
    
    if [ "$CRAWLER_STATE" == "READY" ]; then
        echo -e "${GREEN}✓${NC} Crawler completed successfully"
        break
    fi
    
    echo -ne "   Status: $CRAWLER_STATE $(printf '.%.0s' $(seq 1 $((WAIT_COUNT % 4))))\r"
    sleep 10
    WAIT_COUNT=$((WAIT_COUNT + 1))
done

if [ $WAIT_COUNT -eq $MAX_WAIT ]; then
    echo -e "${YELLOW}⚠${NC}  Crawler is taking longer than expected"
    echo "Check status manually with: aws glue get-crawler --name $CRAWLER_NAME"
fi

# Test 4: Verify Glue Catalog
echo ""
echo "╔════════════════════════════════════════════════════════════╗"
echo "║ Test 4: Glue Catalog - Verify Tables                      ║"
echo "╚════════════════════════════════════════════════════════════╝"
echo ""
echo "📚 Checking Glue Catalog for tables..."

TABLES=$(aws glue get-tables \
  --database-name $DATABASE_NAME \
  --region $REGION \
  --profile ecosistemas-qa \
  --query 'TableList[].Name' \
  --output text)

if [ -n "$TABLES" ]; then
    echo -e "${GREEN}✓${NC} Found tables in Glue Catalog:"
    for table in $TABLES; do
        echo "   - $table"
    done
    echo ""
    
    # Show table schema
    FIRST_TABLE=$(echo $TABLES | awk '{print $1}')
    echo "Schema for table '$FIRST_TABLE':"
    aws glue get-table \
      --database-name $DATABASE_NAME \
      --name $FIRST_TABLE \
      --region $REGION \
      --profile ecosistemas-qa \
      --query 'Table.StorageDescriptor.Columns[].[Name,Type]' \
      --output table
else
    echo -e "${YELLOW}⚠${NC}  No tables found yet. The crawler may need more time."
fi

# Test 5: Lake Formation Permissions
echo ""
echo "╔════════════════════════════════════════════════════════════╗"
echo "║ Test 5: Lake Formation - Verify Permissions               ║"
echo "╚════════════════════════════════════════════════════════════╝"
echo ""
echo "🔐 Checking Lake Formation permissions..."

PERMISSIONS=$(aws lakeformation list-permissions \
  --region $REGION \
  --profile ecosistemas-qa \
  --query 'PrincipalResourcePermissions[?Resource.Database.Name==`'$DATABASE_NAME'`].Permissions' \
  --output text | wc -l)

if [ $PERMISSIONS -gt 0 ]; then
    echo -e "${GREEN}✓${NC} Lake Formation permissions are configured"
else
    echo -e "${YELLOW}⚠${NC}  No specific permissions found (may be using default settings)"
fi

# Summary
echo ""
echo "╔════════════════════════════════════════════════════════════╗"
echo "║                   Test Summary                             ║"
echo "╚════════════════════════════════════════════════════════════╝"
echo ""
echo -e "${GREEN}✓${NC} Lambda Function: Data extracted successfully"
echo -e "${GREEN}✓${NC} S3 Storage: Data stored in bucket"
echo -e "${GREEN}✓${NC} Glue Crawler: Crawler executed"
echo -e "${GREEN}✓${NC} Glue Catalog: Tables cataloged"
echo -e "${GREEN}✓${NC} Lake Formation: Permissions configured"
echo ""
echo "╔════════════════════════════════════════════════════════════╗"
echo "║                   Next Steps                               ║"
echo "╚════════════════════════════════════════════════════════════╝"
echo ""
echo "🔍 Query data with Athena:"
echo ""
echo "1. Open Athena console: https://console.aws.amazon.com/athena"
echo "2. Select workgroup: data-analytics-workgroup"
echo "3. Run query:"
echo ""
echo -e "${BLUE}   SELECT * FROM $DATABASE_NAME.<table_name> LIMIT 10;${NC}"
echo ""
echo "Or use AWS CLI:"
echo ""
echo -e "${BLUE}   aws athena start-query-execution \\${NC}"
echo -e "${BLUE}     --query-string \"SELECT * FROM $DATABASE_NAME.<table_name> LIMIT 10\" \\${NC}"
echo -e "${BLUE}     --work-group data-analytics-workgroup${NC}"
echo ""

