#!/bin/bash

# Cleanup script for Data Engineering Pipeline
# This script destroys all deployed resources

set -e

echo "╔════════════════════════════════════════════════════════════╗"
echo "║   AWS CDK Data Engineering Pipeline - Cleanup Script      ║"
echo "╚════════════════════════════════════════════════════════════╝"
echo ""

# Colors for output
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo -e "${YELLOW}⚠️  WARNING: This will delete all resources and data!${NC}"
echo ""
echo "This includes:"
echo "  - Lambda functions"
echo "  - S3 buckets and all data"
echo "  - Glue database and tables"
echo "  - Athena workgroup"
echo "  - IAM roles and permissions"
echo ""
read -p "Are you sure you want to continue? (yes/no): " CONFIRMATION

if [ "$CONFIRMATION" != "yes" ]; then
    echo "Cleanup cancelled."
    exit 0
fi

echo ""
echo "🗑️  Destroying stack..."
echo ""

cdk destroy --force

if [ $? -eq 0 ]; then
    echo ""
    echo "╔════════════════════════════════════════════════════════════╗"
    echo "║            Cleanup Completed Successfully! ✅              ║"
    echo "╚════════════════════════════════════════════════════════════╝"
    echo ""
    echo "All resources have been deleted."
else
    echo ""
    echo -e "${RED}❌ Cleanup failed${NC}"
    echo "You may need to manually delete some resources from the AWS Console."
    exit 1
fi

