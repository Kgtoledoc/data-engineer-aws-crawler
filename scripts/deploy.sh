#!/bin/bash

# Deployment script for Data Engineering Pipeline
# This script automates the deployment process

set -e  # Exit on error

echo "╔════════════════════════════════════════════════════════════╗"
echo "║   AWS CDK Data Engineering Pipeline - Deployment Script   ║"
echo "╚════════════════════════════════════════════════════════════╝"
echo ""

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Check prerequisites
echo "📋 Checking prerequisites..."

# Check Python
if ! command -v python3 &> /dev/null; then
    echo -e "${RED}❌ Python 3 is not installed${NC}"
    exit 1
fi
echo -e "${GREEN}✓${NC} Python 3 found: $(python3 --version)"

# Check Node.js
if ! command -v node &> /dev/null; then
    echo -e "${RED}❌ Node.js is not installed${NC}"
    exit 1
fi
echo -e "${GREEN}✓${NC} Node.js found: $(node --version)"

# Check AWS CLI
if ! command -v aws &> /dev/null; then
    echo -e "${RED}❌ AWS CLI is not installed${NC}"
    exit 1
fi
echo -e "${GREEN}✓${NC} AWS CLI found"

# Check CDK
if ! command -v cdk &> /dev/null; then
    echo -e "${RED}❌ AWS CDK is not installed${NC}"
    echo "Install it with: npm install -g aws-cdk"
    exit 1
fi
echo -e "${GREEN}✓${NC} AWS CDK found: $(cdk --version)"

# Check AWS credentials
echo ""
echo "🔐 Checking AWS credentials..."

# Check if AWS_PROFILE is set, if not, try ecosistemas-qa
if [ -z "$AWS_PROFILE" ]; then
    echo "Setting AWS_PROFILE to ecosistemas-qa..."
    export AWS_PROFILE=ecosistemas-qa
fi

if ! aws sts get-caller-identity &> /dev/null; then
    echo -e "${RED}❌ AWS credentials not configured${NC}"
    echo "Run: aws configure --profile ecosistemas-qa"
    echo "Or run: ./setup-profile.sh"
    exit 1
fi

ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
REGION=us-east-1
echo -e "${GREEN}✓${NC} AWS Account: $ACCOUNT_ID"
echo -e "${GREEN}✓${NC} AWS Region: $REGION"

# Install Python dependencies
echo ""
echo "📦 Installing Python dependencies..."
pip install -q -r requirements.txt
echo -e "${GREEN}✓${NC} Dependencies installed"

# Check if CDK is bootstrapped
echo ""
echo "🚀 Checking CDK bootstrap..."
if ! aws cloudformation describe-stacks --stack-name CDKToolkit --region $REGION &>/dev/null; then
    echo -e "${YELLOW}⚠${NC}  CDK not bootstrapped for this account/region"
    echo "Bootstrapping CDK..."
    cdk bootstrap aws://$ACCOUNT_ID/$REGION
    echo -e "${GREEN}✓${NC} CDK bootstrapped"
else
    echo -e "${GREEN}✓${NC} CDK already bootstrapped"
fi

# Synthesize template
echo ""
echo "🔨 Synthesizing CloudFormation template..."
cdk synth > /dev/null
echo -e "${GREEN}✓${NC} Template synthesized"

# Deploy stack
echo ""
echo "🚀 Deploying stack..."
echo -e "${YELLOW}This may take 5-10 minutes...${NC}"
echo ""

cdk deploy --require-approval never

# Get outputs
echo ""
echo "╔════════════════════════════════════════════════════════════╗"
echo "║               Deployment Successful! 🎉                    ║"
echo "╚════════════════════════════════════════════════════════════╝"
echo ""
echo "📊 Stack Outputs:"
aws cloudformation describe-stacks \
  --stack-name DataPipelineStack \
  --region $REGION \
  --query 'Stacks[0].Outputs[].[OutputKey,OutputValue]' \
  --output table

echo ""
echo "╔════════════════════════════════════════════════════════════╗"
echo "║                     Next Steps                             ║"
echo "╚════════════════════════════════════════════════════════════╝"
echo ""
echo "1️⃣  Test Lambda function:"
echo "   ./scripts/test_pipeline.sh"
echo ""
echo "2️⃣  Monitor resources:"
echo "   aws cloudformation describe-stack-resources --stack-name DataPipelineStack"
echo ""
echo "3️⃣  View CloudWatch logs:"
echo "   aws logs tail /aws/lambda/<function-name> --follow"
echo ""
echo "4️⃣  To destroy the stack:"
echo "   cdk destroy"
echo ""

