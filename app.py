#!/usr/bin/env python3
import os
import aws_cdk as cdk
from stacks.data_pipeline_stack import DataPipelineStack

app = cdk.App()

# Environment configuration
env = cdk.Environment(
    account=os.getenv('CDK_DEFAULT_ACCOUNT'),
    region=os.getenv('CDK_DEFAULT_REGION', 'us-east-1')
)

# Create the main data pipeline stack
DataPipelineStack(
    app, 
    "DataPipelineStack",
    env=env,
    description="Serverless data pipeline with Lambda, S3, Glue, Lake Formation, and Athena"
)

app.synth()

