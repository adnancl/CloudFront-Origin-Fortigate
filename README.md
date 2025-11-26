AWS IP Ranges API - Terraform Configuration
This Terraform configuration deploys a CloudFront distribution with a Lambda Function URL that returns AWS IP prefixes from the official ip-ranges.json file.

Original Source
Converted from: https://github.com/aws-samples/aws-ipranges-api

Architecture
Lambda Function: Python function that fetches and filters AWS IP ranges
Lambda Function URL: Provides HTTPS endpoint for the Lambda function
CloudFront Distribution: CDN layer with caching and security policies
Origin Access Control: Secures Lambda Function URL access
CloudWatch Logs: Captures Lambda execution logs
Prerequisites
Terraform >= 1.0
AWS CLI configured with appropriate credentials
AWS account with permissions to create:
Lambda functions
CloudFront distributions
IAM roles and policies
CloudWatch log groups
File Structure
.
├── main.tf                 # Main Terraform configuration
├── lambda_function.py      # Lambda function code
├── terraform.tfvars        # Your variable values (create this)
└── README.md              # This file
Deployment Steps
1. Create the Lambda function file
Save the Lambda function code to lambda_function.py in the same directory as main.tf.

2. Create terraform.tfvars (Optional)
Create a terraform.tfvars file to customize your deployment:

hcl
aws_region               = "us-east-1"
stack_name               = "aws-ipranges-api"
aws_services             = ["CLOUDFRONT_ORIGIN_FACING"]
python_runtime           = "python3.13"
cpu_architecture         = "arm64"
enable_ipv6              = true
viewer_protocol_policy   = "redirect-to-https"
cache_policy             = "CachingDisabled"
response_header_policy   = "SecurityHeadersPolicy"
3. Initialize Terraform
bash
terraform init
4. Review the Plan
bash
terraform plan
5. Deploy
bash
terraform apply
Type yes when prompted to confirm.

6. Get Outputs
After deployment completes, you'll see outputs including:

cloudfront_url              = "https://d1234567890abc.cloudfront.net"
cloudfront_console          = "https://console.aws.amazon.com/cloudfront/..."
lambda_function_log         = "https://console.aws.amazon.com/cloudwatch/..."
lambda_function_name        = "aws-ipranges-api-lambdaFunction-xxxxx"
cloudfront_distribution_id  = "E1234567890ABC"
Usage Examples
Once deployed, access the CloudFront URL:

bash
# Get default service IP ranges (CLOUDFRONT_ORIGIN_FACING)
curl https://d1234567890abc.cloudfront.net/

# List all available services
curl https://d1234567890abc.cloudfront.net/SERVICE

# Get IP ranges for specific service
curl https://d1234567890abc.cloudfront.net/SERVICE/S3

# Get IP ranges for specific region
curl https://d1234567890abc.cloudfront.net/REGION/us-east-1

# Get IP ranges for service in specific region
curl https://d1234567890abc.cloudfront.net/SERVICE/EC2/us-west-2

# Search for IP address
curl https://d1234567890abc.cloudfront.net/SEARCH/52.94.76.0

# Get only IPv4 ranges
curl https://d1234567890abc.cloudfront.net/ipv4.txt

# Get only IPv6 ranges
curl https://d1234567890abc.cloudfront.net/ipv6.txt

# Get sync token
curl https://d1234567890abc.cloudfront.net/synctoken

# Get create date
curl https://d1234567890abc.cloudfront.net/createdate
Variables
Variable	Description	Type	Default
aws_region	AWS region to deploy resources	string	us-east-1
stack_name	Stack name for resource naming	string	aws-ipranges-api
aws_services	Default AWS services to return	list(string)	["CLOUDFRONT_ORIGIN_FACING"]
python_runtime	Python runtime version	string	python3.13
cpu_architecture	Lambda architecture	string	arm64
enable_ipv6	Enable IPv6 for CloudFront	bool	true
viewer_protocol_policy	Viewer protocol policy	string	redirect-to-https
cache_policy	CloudFront cache policy	string	CachingDisabled
response_header_policy	Response header policy	string	SecurityHeadersPolicy
Available AWS Services
AMAZON
AMAZON_APPFLOW
AMAZON_CONNECT
API_GATEWAY
AURORA_DSQL
CHIME_MEETINGS
CHIME_VOICECONNECTOR
CLOUD9
CLOUDFRONT
CLOUDFRONT_ORIGIN_FACING
CODEBUILD
DATADEPOT
DYNAMODB
EBS
EC2
EC2_INSTANCE_CONNECT
GLOBALACCELERATOR
IVS_LOW_LATENCY
IVS_REALTIME
KINESIS_VIDEO_STREAMS
MEDIA_PACKAGE_V2
ROUTE53
ROUTE53_HEALTHCHECKS
ROUTE53_HEALTHCHECKS_PUBLISHING
ROUTE53_RESOLVER
S3
WORKSPACES_GATEWAYS
Cleanup
To remove all resources:

bash
terraform destroy
Type yes when prompted to confirm.

Important Notes
CloudFront Propagation: After deployment, CloudFront distribution may take 10-15 minutes to fully propagate.
Lambda Function URL: The Lambda function uses AWS IAM authentication and is accessed through CloudFront with Origin Access Control.
Costs: This solution incurs costs for:
Lambda invocations and compute time
CloudFront requests and data transfer
CloudWatch Logs storage
Architecture Choice: Using arm64 (Graviton2) is more cost-effective than x86_64 for Lambda.
Differences from CloudFormation
Resource Naming: Terraform uses a random ID generator instead of CloudFormation's stack ID
Lambda Deployment: Terraform requires the Python file to be zipped; CloudFormation supported inline code
No Drift Detection: Unlike CloudFormation, Terraform doesn't automatically detect drift
State Management: Terraform uses state files (consider using remote state for production)
Troubleshooting
Lambda Function Not Working
Check CloudWatch Logs using the output URL
Verify IAM permissions are correctly applied
Ensure Lambda function URL is accessible
CloudFront Returns Errors
Wait 10-15 minutes for CloudFront propagation
Check Origin Access Control configuration
Verify Lambda permissions for CloudFront
Terraform Apply Fails
Ensure AWS credentials are configured
Check for existing resources with the same name
Verify AWS service quotas
License
MIT-0 License - See CloudFormation template for full license text.

Copyright Amazon.com, Inc. or its affiliates. All Rights Reserved.

