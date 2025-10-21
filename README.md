# AWS CDK Python Technical Test - Data Engineering

## Overview

This project implements a complete serverless data pipeline using AWS CDK with Python. The pipeline extracts data from a public API, stores it in S3, catalogs it with AWS Glue, and makes it queryable through Amazon Athena, with permissions managed through AWS Lake Formation.

## Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                          AWS Cloud                              │
│                                                                 │
│  ┌──────────┐     ┌──────────────┐     ┌─────────────────┐   │
│  │          │     │              │     │                 │   │
│  │  Lambda  │────▶│   S3 Bucket  │────▶│  Glue Crawler  │   │
│  │          │     │  (Data Lake) │     │                 │   │
│  └──────────┘     └──────────────┘     └────────┬────────┘   │
│       │                                          │            │
│       │ API Call                                 │            │
│       │                                          ▼            │
│  ┌────▼─────┐                             ┌──────────────┐   │
│  │          │                             │              │   │
│  │   API    │                             │ Glue Catalog │   │
│  │          │                             │  (Database)  │   │
│  └──────────┘                             └──────┬───────┘   │
│                                                   │            │
│  ┌──────────────┐                               │            │
│  │              │                               │            │
│  │    Athena    │◀──────────────────────────────┘            │
│  │              │                                             │
│  └──────────────┘                                             │
│         │                                                     │
│         │ Query Results                                      │
│         ▼                                                     │
│  ┌──────────────┐                                             │
│  │   S3 Bucket  │                                             │
│  │   (Results)  │                                             │
│  └──────────────┘                                             │
│                                                                 │
│  Lake Formation manages permissions across all resources      │
└─────────────────────────────────────────────────────────────────┘
```

## Components

### 1. Lambda Function for Data Extraction
- **Purpose**: Extracts data from JSONPlaceholder API
- **Runtime**: Python 3.10
- **Trigger**: EventBridge rule (every 6 hours)
- **Output**: JSON data stored in S3

### 2. S3 Storage
- **Data Lake Bucket**: Stores raw extracted data
- **Athena Results Bucket**: Stores query results
- **Features**: Versioning, encryption, organized by date partitions

### 3. AWS Glue Integration
- **Glue Database**: `data_catalog_db` for data cataloging
- **Glue Crawler**: Discovers schema and creates/updates table definitions
- **Schedule**: Runs every 6 hours after data extraction

### 4. Lake Formation
- **Resource Registration**: S3 bucket registered with Lake Formation
- **Permissions**: 
  - Lambda role: DESCRIBE permissions
  - Glue Crawler role: CREATE_TABLE, ALTER, DESCRIBE permissions
  - Athena users: SELECT permissions on tables

### 5. Amazon Athena
- **Workgroup**: `data-analytics-workgroup`
- **Purpose**: Query data cataloged by Glue
- **Query Results**: Stored in dedicated S3 bucket

## Prerequisites

- AWS CLI configured with appropriate permissions
- AWS CDK v2 installed (`npm install -g aws-cdk`)
- Python 3.10+ with pip
- Node.js (for CDK)

## Installation

1. **Configure AWS Profile** (if using ecosistemas-qa):
   ```bash
   # Option 1: Use the setup script
   ./setup-profile.sh
   
   # Option 2: Manual configuration
   export AWS_PROFILE=ecosistemas-qa
   export CDK_DEFAULT_ACCOUNT=$(aws sts get-caller-identity --profile ecosistemas-qa --query Account --output text)
   export CDK_DEFAULT_REGION=us-east-1
   ```

2. **Install Python dependencies**:
   ```bash
   pip install -r requirements.txt
   ```

3. **Verify AWS credentials**:
   ```bash
   aws sts get-caller-identity
   ```

4. **Bootstrap CDK** (first time only):
   ```bash
   cdk bootstrap
   ```

## Deployment

1. **Synthesize the CloudFormation template**:
   ```bash
   cdk synth
   ```

2. **Deploy the stack**:
   ```bash
   cdk deploy
   ```

3. **Note the outputs**: After deployment, note down the bucket names, Lambda function name, and other outputs.

## Usage

### Test the Data Pipeline

1. **Trigger the Lambda function manually**:
   ```bash
   aws lambda invoke \
     --function-name <LAMBDA_FUNCTION_NAME> \
     --output text \
     response.json
   ```

2. **Verify data in S3**:
   ```bash
   aws s3 ls s3://<DATA_BUCKET_NAME>/raw-data/ --recursive
   ```

3. **Run the Glue Crawler**:
   ```bash
   aws glue start-crawler --name <CRAWLER_NAME>
   ```

4. **Check the Glue Catalog**:
   ```bash
   aws glue get-tables --database-name data_catalog_db
   ```

5. **Query with Athena**:
   ```bash
   # Using AWS Console or CLI
   aws athena start-query-execution \
     --query-string "SELECT * FROM data_catalog_db.raw_data LIMIT 10" \
     --work-group data-analytics-workgroup
   ```

## Testing

Run the unit tests:

```bash
# Run all tests
pytest

# Run with coverage
pytest --cov=.

# Run specific test file
pytest tests/test_data_pipeline_stack.py -v
```

## Sample Test Scenarios

### Scenario 1: Data Extraction
1. Trigger Lambda function
2. Verify data appears in S3 bucket under `raw-data/YYYY/MM/DD/`
3. Check CloudWatch logs for successful execution

### Scenario 2: Data Cataloging
1. After data is in S3, run Glue Crawler
2. Wait for crawler to complete
3. Verify table created in Glue Catalog:
   ```bash
   aws glue get-table --database-name data_catalog_db --name <table_name>
   ```

### Scenario 3: Data Querying
1. Open Athena console or use CLI
2. Select `data-analytics-workgroup`
3. Run query:
   ```sql
   SELECT * FROM data_catalog_db.<table_name> LIMIT 10;
   ```
4. Verify results appear

### Scenario 4: Lake Formation Permissions
1. Try accessing data without proper permissions (should fail)
2. Grant permissions through Lake Formation
3. Retry access (should succeed)

## Project Structure

```
mps-group/
├── app.py                          # CDK app entry point
├── cdk.json                        # CDK configuration
├── requirements.txt                # Python dependencies
├── stacks/
│   ├── __init__.py
│   └── data_pipeline_stack.py     # Main CDK stack
├── lambda_functions/
│   ├── __init__.py
│   └── data_extractor.py          # Lambda function code
├── tests/
│   ├── __init__.py
│   └── test_data_pipeline_stack.py # Unit tests
└── README.md                       # This file
```

## Cleanup

To avoid incurring charges, destroy the stack when done:

```bash
cdk destroy
```

**Note**: This will delete all resources including S3 buckets and their contents.

## Troubleshooting

### Lambda Function Fails
- Check CloudWatch Logs: `/aws/lambda/<function-name>`
- Verify IAM permissions for S3 write access
- Ensure API endpoint is accessible

### Glue Crawler Issues
- Verify S3 bucket has data in the correct path
- Check Glue Crawler IAM role permissions
- Review crawler logs in CloudWatch

### Athena Query Fails
- Ensure Glue Crawler has run successfully
- Verify table exists in Glue Catalog
- Check Lake Formation permissions
- Ensure Athena results bucket is accessible

### Lake Formation Permissions
- Verify resources are registered with Lake Formation
- Check IAM policies don't conflict with Lake Formation
- Use Lake Formation console to verify permissions

## Bonus: DataZone Integration (Optional)

To add DataZone integration:

1. Go to AWS DataZone console
2. Create a Domain
3. Create a Project
4. Create an Environment
5. Add Data Source pointing to Glue database
6. Create Data Asset from your table

**Note**: DataZone setup is done manually through the AWS Console as specified in the requirements.

## Cost Considerations

- **Lambda**: Pay per invocation (6 times/day with default schedule)
- **S3**: Pay for storage and requests
- **Glue Crawler**: Pay per DPU-hour
- **Athena**: Pay per TB of data scanned
- **Lake Formation**: No additional charge

Estimated cost: < $5/month with default configuration and minimal usage.

## Security Best Practices

- ✅ All S3 buckets have encryption enabled
- ✅ Public access is blocked on all S3 buckets
- ✅ IAM roles follow least privilege principle
- ✅ Lake Formation provides fine-grained access control
- ✅ All data is stored in private VPC (if configured)

## Next Steps

1. Implement data validation in Lambda function
2. Add data transformation logic
3. Set up CloudWatch alarms for failures
4. Implement data quality checks
5. Add more comprehensive error handling
6. Set up CI/CD pipeline for automated deployments

## References

- [AWS CDK Documentation](https://docs.aws.amazon.com/cdk/)
- [AWS Glue Documentation](https://docs.aws.amazon.com/glue/)
- [AWS Lake Formation Documentation](https://docs.aws.amazon.com/lake-formation/)
- [Amazon Athena Documentation](https://docs.aws.amazon.com/athena/)

## License

This project is for technical assessment purposes.

