terraform {
  required_version = ">= 1.0"
  
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

# Generate a unique ID similar to CloudFormation's stack ID
resource "random_id" "unique" {
  byte_length = 4
}

locals {
  stack_name = var.stack_name
  unique_id  = random_id.unique.hex
  
  cache_policy_map = {
    "CachingDisabled"                          = "4135ea2d-6df8-44a3-9df3-4b5a84be39ad"
    "CachingOptimized"                         = "658327ea-f89d-4fab-a63d-7e88639e58f6"
    "CachingOptimizedForUncompressedObjects"   = "b2884449-e4de-46a7-ac36-70bc7f1ddd6d"
    "UseOriginCacheControlHeaders"             = "83da9c7e-98b4-4e11-a168-04f0df8e2c65"
  }
  
  response_header_policy_map = {
    "CORS-and-SecurityHeadersPolicy"              = "e61eb60c-9c35-4d20-a928-2b84e02af89c"
    "CORS-With-Preflight"                         = "5cc3b908-e619-4b99-88e5-2cf7f45965bd"
    "CORS-with-preflight-and-SecurityHeadersPolicy" = "eaab4381-ed33-4a86-88ca-d9558dc6cd63"
    "SecurityHeadersPolicy"                       = "67f7725c-6f97-4210-82d7-5512b31e9d03"
    "SimpleCORS"                                  = "60669652-455b-4ae9-85a4-c4c02393f86c"
  }
  
  common_tags = {
    StackName = local.stack_name
    GitHub    = "https://github.com/aws-samples/aws-ipranges-api"
  }
}

# IAM Role for Lambda Function
resource "aws_iam_role" "lambda_function" {
  name = "${local.stack_name}-lambdaFunction-${local.unique_id}"
  
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Service = "lambda.amazonaws.com"
        }
        Action = "sts:AssumeRole"
      }
    ]
  })
  
  tags = local.common_tags
}

# IAM Policy for Lambda Function
resource "aws_iam_role_policy" "lambda_function" {
  name = "lambdaFunctionPolicy"
  role = aws_iam_role.lambda_function.id
  
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = "${aws_cloudwatch_log_group.lambda_function.arn}:*"
      }
    ]
  })
}

# CloudWatch Log Group
resource "aws_cloudwatch_log_group" "lambda_function" {
  name              = "/aws/lambda/${local.stack_name}-lambdaFunction-${local.unique_id}"
  retention_in_days = 0  # Set to 0 for indefinite retention, or specify a value
  
  tags = local.common_tags
}

# Lambda Function
resource "aws_lambda_function" "main" {
  function_name = "${local.stack_name}-lambdaFunction-${local.unique_id}"
  description   = "[${local.stack_name}] - Returns AWS IP prefixes for CloudFront"
  role          = aws_iam_role.lambda_function.arn
  handler       = "index.lambda_handler"
  runtime       = var.python_runtime
  memory_size   = 1769
  timeout       = 25
  architectures = [var.cpu_architecture]
  
  environment {
    variables = {
      SERVICES = join(",", var.aws_services)
    }
  }
  
  filename         = "${path.module}/lambda_function.zip"
  source_code_hash = data.archive_file.lambda_zip.output_base64sha256
  
  tags = merge(
    local.common_tags,
    {
      Description = "Returns AWS IP prefixes from ip-ranges.json"
    }
  )
  
  depends_on = [aws_cloudwatch_log_group.lambda_function]
}

# Create zip file for Lambda function
data "archive_file" "lambda_zip" {
  type        = "zip"
  output_path = "${path.module}/lambda_function.zip"
  
  source {
    content  = file("${path.module}/lambda_function.py")
    filename = "index.py"
  }
}

# Lambda Version
resource "aws_lambda_alias" "main" {
  name             = "v1"
  description      = "Version 1.0"
  function_name    = aws_lambda_function.main.arn
  function_version = aws_lambda_function.main.version
}

# Lambda Function URL
resource "aws_lambda_function_url" "main" {
  function_name      = aws_lambda_function.main.function_name
  authorization_type = "AWS_IAM"
}

# Lambda Permission for CloudFront
resource "aws_lambda_permission" "cloudfront" {
  statement_id       = "AllowCloudFrontInvoke"
  action             = "lambda:InvokeFunctionUrl"
  function_name      = aws_lambda_function.main.function_name
  principal          = "cloudfront.amazonaws.com"
  source_arn         = aws_cloudfront_distribution.main.arn
  function_url_auth_type = "AWS_IAM"
}

# CloudFront Origin Access Control
resource "aws_cloudfront_origin_access_control" "main" {
  name                              = "${local.stack_name}-cloudFrontOriginAccessControl-${local.unique_id}"
  description                       = "OAC for ${local.stack_name}-lambdaFunction-${local.unique_id}"
  origin_access_control_origin_type = "lambda"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

# CloudFront Distribution
resource "aws_cloudfront_distribution" "main" {
  enabled             = true
  is_ipv6_enabled     = var.enable_ipv6
  http_version        = "http2and3"
  comment             = "CloudFront distribution for ${local.stack_name}-lambdaFunction-${local.unique_id}"
  
  origin {
    domain_name              = replace(replace(aws_lambda_function_url.main.function_url, "https://", ""), "/", "")
    origin_id                = "${local.stack_name}-lambdaFunction-${local.unique_id}"
    origin_access_control_id = aws_cloudfront_origin_access_control.main.id
    
    custom_origin_config {
      http_port              = 443
      https_port             = 443
      origin_protocol_policy = "https-only"
      origin_ssl_protocols   = ["TLSv1.2"]
    }
  }
  
  default_cache_behavior {
    allowed_methods        = ["GET", "HEAD"]
    cached_methods         = ["GET", "HEAD"]
    target_origin_id       = "${local.stack_name}-lambdaFunction-${local.unique_id}"
    viewer_protocol_policy = var.viewer_protocol_policy
    compress               = true
    
    cache_policy_id            = local.cache_policy_map[var.cache_policy]
    origin_request_policy_id   = "b689b0a8-53d0-40ab-baf2-68738e2966ac"  # AllViewerExceptHostHeader
    response_headers_policy_id = local.response_header_policy_map[var.response_header_policy]
  }
  
  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }
  
  viewer_certificate {
    cloudfront_default_certificate = true
  }
  
  tags = local.common_tags
}

# Data source to get current AWS region, account, and partition
data "aws_region" "current" {}
data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}

#------------------------------------------------------------
# Variables
#------------------------------------------------------------

variable "aws_region" {
  description = "AWS region to deploy resources"
  type        = string
  default     = "us-east-1"
}

variable "stack_name" {
  description = "Stack name for resource naming"
  type        = string
  default     = "aws-ipranges-api"
}

variable "aws_services" {
  description = "Default AWS Service IP prefixes to return separated by commas"
  type        = list(string)
  default     = ["CLOUDFRONT_ORIGIN_FACING"]
  
  validation {
    condition = alltrue([
      for service in var.aws_services : contains([
        "AMAZON", "AMAZON_APPFLOW", "AMAZON_CONNECT", "API_GATEWAY", "AURORA_DSQL",
        "CHIME_MEETINGS", "CHIME_VOICECONNECTOR", "CLOUD9", "CLOUDFRONT",
        "CLOUDFRONT_ORIGIN_FACING", "CODEBUILD", "DATADEPOT", "DYNAMODB", "EBS",
        "EC2", "EC2_INSTANCE_CONNECT", "GLOBALACCELERATOR", "IVS_LOW_LATENCY",
        "IVS_REALTIME", "KINESIS_VIDEO_STREAMS", "MEDIA_PACKAGE_V2", "ROUTE53",
        "ROUTE53_HEALTHCHECKS", "ROUTE53_HEALTHCHECKS_PUBLISHING", "ROUTE53_RESOLVER",
        "S3", "WORKSPACES_GATEWAYS"
      ], service)
    ])
    error_message = "Invalid AWS service specified."
  }
}

variable "python_runtime" {
  description = "Python 3 runtime version"
  type        = string
  default     = "python3.13"
  
  validation {
    condition     = can(regex("^python3\\.\\d{1,2}$", var.python_runtime))
    error_message = "Must be a valid Python version (e.g., python3.13)."
  }
}

variable "cpu_architecture" {
  description = "Instruction set architecture"
  type        = string
  default     = "arm64"
  
  validation {
    condition     = contains(["x86_64", "arm64"], var.cpu_architecture)
    error_message = "Must be either x86_64 or arm64."
  }
}

variable "enable_ipv6" {
  description = "Enable IPv6 for CloudFront distribution"
  type        = bool
  default     = true
}

variable "viewer_protocol_policy" {
  description = "Communication policy between viewer and CloudFront"
  type        = string
  default     = "redirect-to-https"
  
  validation {
    condition     = contains(["allow-all", "https-only", "redirect-to-https"], var.viewer_protocol_policy)
    error_message = "Must be one of: allow-all, https-only, redirect-to-https."
  }
}

variable "cache_policy" {
  description = "Managed cache policy"
  type        = string
  default     = "CachingDisabled"
  
  validation {
    condition = contains([
      "CachingDisabled",
      "CachingOptimized",
      "CachingOptimizedForUncompressedObjects",
      "UseOriginCacheControlHeaders"
    ], var.cache_policy)
    error_message = "Invalid cache policy specified."
  }
}

variable "response_header_policy" {
  description = "Managed response headers policy"
  type        = string
  default     = "SecurityHeadersPolicy"
  
  validation {
    condition = contains([
      "SecurityHeadersPolicy",
      "CORS-and-SecurityHeadersPolicy",
      "CORS-With-Preflight",
      "CORS-with-preflight-and-SecurityHeadersPolicy",
      "SimpleCORS"
    ], var.response_header_policy)
    error_message = "Invalid response header policy specified."
  }
}

#------------------------------------------------------------
# Outputs
#------------------------------------------------------------

output "cloudfront_url" {
  description = "CloudFront distribution URL"
  value       = "https://${aws_cloudfront_distribution.main.domain_name}"
}

output "cloudfront_console" {
  description = "CloudFront console URL"
  value       = "https://console.aws.amazon.com/cloudfront/home#/distributions/${aws_cloudfront_distribution.main.id}"
}

output "lambda_function_log" {
  description = "CloudWatch log group for Lambda function"
  value       = "https://console.aws.amazon.com/cloudwatch/home?region=${data.aws_region.current.name}#logsV2:log-groups/log-group/${replace(aws_cloudwatch_log_group.lambda_function.name, "/", "$252F")}"
}

output "lambda_function_name" {
  description = "Lambda function name"
  value       = aws_lambda_function.main.function_name
}

output "cloudfront_distribution_id" {
  description = "CloudFront distribution ID"
  value       = aws_cloudfront_distribution.main.id
}