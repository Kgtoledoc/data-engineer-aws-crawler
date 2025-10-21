import json
import boto3
import urllib3
import os
from datetime import datetime
import logging

# Configure logging
logger = logging.getLogger()
logger.setLevel(logging.INFO)

# Initialize clients
s3_client = boto3.client('s3')
http = urllib3.PoolManager()

def handler(event, context):
    """
    Lambda function to extract data from public API and store in S3
    """
    try:
        # Get environment variables
        bucket_name = os.environ['DATA_BUCKET']
        api_url = os.environ.get('API_URL', 'https://jsonplaceholder.typicode.com/users')
        
        logger.info(f"Fetching data from API: {api_url}")
        
        # Call the public API
        response = http.request('GET', api_url)
        
        if response.status != 200:
            raise Exception(f"API request failed with status code: {response.status}")
        
        # Parse the response
        data = json.loads(response.data.decode('utf-8'))
        logger.info(f"Successfully fetched {len(data)} records from API")
        
        # Generate filename with timestamp
        timestamp = datetime.now().strftime('%Y%m%d_%H%M%S')
        file_key = f"raw-data/{datetime.now().strftime('%Y/%m/%d')}/users_{timestamp}.jsonl"
        
        # Convert data to JSONL format (one JSON object per line)
        # This format is more compatible with Athena/Glue
        jsonl_data = '\n'.join([json.dumps(item) for item in data])
        
        # Upload to S3
        s3_client.put_object(
            Bucket=bucket_name,
            Key=file_key,
            Body=jsonl_data,
            ContentType='application/json'
        )
        
        logger.info(f"Data successfully uploaded to s3://{bucket_name}/{file_key}")
        
        return {
            'statusCode': 200,
            'body': json.dumps({
                'message': 'Data extraction successful',
                'records_count': len(data),
                'bucket': bucket_name,
                'key': file_key,
                'timestamp': datetime.now().isoformat()
            })
        }
        
    except Exception as e:
        logger.error(f"Error extracting data: {str(e)}")
        return {
            'statusCode': 500,
            'body': json.dumps({
                'error': str(e),
                'timestamp': datetime.now().isoformat()
            })
        }

