from aws_cdk import (
    Stack,
    Duration,
    RemovalPolicy,
    CfnOutput,
    aws_s3 as s3,
    aws_lambda as _lambda,
    aws_iam as iam,
    aws_glue as glue,
    aws_lakeformation as lakeformation,
    aws_athena as athena,
    aws_events as events,
    aws_events_targets as targets,
)
from constructs import Construct

class DataPipelineStack(Stack):
    def __init__(self, scope: Construct, construct_id: str, **kwargs) -> None:
        super().__init__(scope, construct_id, **kwargs)

        # ========================================
        # 1.3 S3 Storage
        # ========================================
        
        # Data lake bucket for storing extracted data
        self.data_bucket = s3.Bucket(
            self, "DataLakeBucket",
            bucket_name=f"data-lake-{self.account}-{self.region}",
            versioned=True,
            encryption=s3.BucketEncryption.S3_MANAGED,
            removal_policy=RemovalPolicy.DESTROY,
            auto_delete_objects=True,
            block_public_access=s3.BlockPublicAccess.BLOCK_ALL
        )
        
        # Athena query results bucket
        self.athena_results_bucket = s3.Bucket(
            self, "AthenaResultsBucket",
            bucket_name=f"athena-results-{self.account}-{self.region}",
            encryption=s3.BucketEncryption.S3_MANAGED,
            removal_policy=RemovalPolicy.DESTROY,
            auto_delete_objects=True,
            block_public_access=s3.BlockPublicAccess.BLOCK_ALL
        )

        # ========================================
        # 1.2 Lambda Function for Data Extraction
        # ========================================
        
        # IAM role for Lambda execution
        lambda_role = iam.Role(
            self, "LambdaExecutionRole",
            assumed_by=iam.ServicePrincipal("lambda.amazonaws.com"),
            managed_policies=[
                iam.ManagedPolicy.from_aws_managed_policy_name("service-role/AWSLambdaBasicExecutionRole")
            ]
        )
        
        # Grant S3 write permissions to Lambda
        self.data_bucket.grant_write(lambda_role)
        
        # Lambda function for data extraction
        self.data_extractor = _lambda.Function(
            self, "DataExtractorFunction",
            runtime=_lambda.Runtime.PYTHON_3_10,
            handler="data_extractor.handler",
            code=_lambda.Code.from_asset("lambda_functions"),
            timeout=Duration.minutes(5),
            memory_size=512,
            role=lambda_role,
            environment={
                "DATA_BUCKET": self.data_bucket.bucket_name,
                "API_URL": "https://jsonplaceholder.typicode.com/users"
            }
        )
        
        # EventBridge rule to trigger Lambda periodically (optional)
        schedule_rule = events.Rule(
            self, "DataExtractionSchedule",
            schedule=events.Schedule.rate(Duration.hours(6)),
            description="Trigger data extraction every 6 hours"
        )
        schedule_rule.add_target(targets.LambdaFunction(self.data_extractor))

        # ========================================
        # 1.4 AWS Glue Integration
        # ========================================
        
        # Glue Database
        self.glue_database = glue.CfnDatabase(
            self, "DataCatalogDatabase",
            catalog_id=self.account,
            database_input=glue.CfnDatabase.DatabaseInputProperty(
                name="data_catalog_db",
                description="Database for cataloging extracted data"
            )
        )
        
        # IAM role for Glue Crawler
        glue_crawler_role = iam.Role(
            self, "GlueCrawlerRole",
            assumed_by=iam.ServicePrincipal("glue.amazonaws.com"),
            managed_policies=[
                iam.ManagedPolicy.from_aws_managed_policy_name("service-role/AWSGlueServiceRole")
            ]
        )
        
        # Grant S3 read permissions to Glue Crawler
        self.data_bucket.grant_read(glue_crawler_role)
        
        # ========================================
        # 1.4.1 AWS Glue Custom Classifier for JSONL
        # ========================================
        # Create a custom classifier to help the crawler understand JSONL format
        self.jsonl_classifier = glue.CfnClassifier(
            self, "JsonlClassifier",
            json_classifier=glue.CfnClassifier.JsonClassifierProperty(
                name="jsonl-classifier",
                json_path="$[*]"
            )
        )
        
        # Glue Crawler - Configured with custom classifier for JSONL
        self.glue_crawler = glue.CfnCrawler(
            self, "DataCrawler",
            role=glue_crawler_role.role_arn,
            database_name=self.glue_database.ref,
            targets=glue.CfnCrawler.TargetsProperty(
                s3_targets=[
                    glue.CfnCrawler.S3TargetProperty(
                        path=f"s3://{self.data_bucket.bucket_name}/raw-data/"
                    )
                ]
            ),
            schedule=glue.CfnCrawler.ScheduleProperty(
                schedule_expression="cron(0 */6 * * ? *)"  # Run every 6 hours
            ),
            schema_change_policy=glue.CfnCrawler.SchemaChangePolicyProperty(
                update_behavior="UPDATE_IN_DATABASE",
                delete_behavior="LOG"
            ),
            classifiers=[self.jsonl_classifier.ref]  # Use our custom classifier
        )

        # ========================================
        # 1.5 Lake Formation Setup (Simplified)
        # ========================================
        
        # Note: Lake Formation is configured to use only IAM access control
        # This allows Glue Crawler to work with traditional IAM permissions
        # No additional Lake Formation resources needed

        # ========================================
        # 1.6 Amazon Athena Configuration
        # ========================================
        
        # Athena Workgroup
        self.athena_workgroup = athena.CfnWorkGroup(
            self, "DataAnalyticsWorkgroup",
            name="data-analytics-workgroup",
            description="Workgroup for querying the data catalog",
            work_group_configuration=athena.CfnWorkGroup.WorkGroupConfigurationProperty(
                result_configuration=athena.CfnWorkGroup.ResultConfigurationProperty(
                    output_location=f"s3://{self.athena_results_bucket.bucket_name}/query-results/"
                ),
                enforce_work_group_configuration=True,
                publish_cloud_watch_metrics_enabled=True
            )
        )

        # ========================================
        # Outputs
        # ========================================
        
        CfnOutput(
            self, "DataBucketName",
            value=self.data_bucket.bucket_name,
            description="Name of the data lake S3 bucket"
        )
        
        CfnOutput(
            self, "AthenaBucketName",
            value=self.athena_results_bucket.bucket_name,
            description="Name of the Athena query results bucket"
        )
        
        CfnOutput(
            self, "LambdaFunctionName",
            value=self.data_extractor.function_name,
            description="Name of the data extractor Lambda function"
        )
        
        CfnOutput(
            self, "GlueDatabaseName",
            value=self.glue_database.ref,
            description="Name of the Glue catalog database"
        )
        
        CfnOutput(
            self, "GlueCrawlerName",
            value=self.glue_crawler.ref,
            description="Name of the Glue crawler"
        )
        
        CfnOutput(
            self, "AthenaWorkgroupName",
            value=self.athena_workgroup.name,
            description="Name of the Athena workgroup"
        )
        
        CfnOutput(
            self, "JsonlClassifierName",
            value=self.jsonl_classifier.ref,
            description="Name of the custom JSONL classifier"
        )

