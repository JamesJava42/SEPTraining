###############################################################################
# Homework 4 - dev environment
# Wires every module together. Run from this directory:
#   terraform init
#   terraform plan -var-file=terraform.tfvars
#   terraform apply -var-file=terraform.tfvars
###############################################################################

terraform {
  required_version = ">= 1.5.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    null = {
      source  = "hashicorp/null"
      version = "~> 3.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
  }
  # Remote backend is optional. Comment out for local state during demo.
  # backend "s3" {
  #   bucket = "ricky-tfstate-hw4"
  #   key    = "dev/terraform.tfstate"
  #   region = "us-east-1"
  # }
}

provider "aws" {
  region = var.aws_region
  default_tags {
    tags = {
      Project   = var.project
      Env       = var.env
      ManagedBy = "Terraform"
      Owner     = "ricky"
    }
  }
}

# ----------------------------------------------------------------------------
# Data sources
# ----------------------------------------------------------------------------
data "aws_caller_identity" "current" {}
data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  name_prefix = "${var.project}-${var.env}"
  az_count    = 2
  azs         = slice(data.aws_availability_zones.available.names, 0, local.az_count)
}

# ----------------------------------------------------------------------------
# 1) S3 buckets - raw data, cleaned data, parquet, models, lambda artifacts
# ----------------------------------------------------------------------------
module "s3" {
  source      = "../../modules/s3"
  name_prefix = local.name_prefix
}

# ----------------------------------------------------------------------------
# 2) Cognito user pool + client for API Gateway authorizer
# ----------------------------------------------------------------------------
module "cognito" {
  source        = "../../modules/cognito"
  name_prefix   = local.name_prefix
  callback_urls = var.cognito_callback_urls
}

# ----------------------------------------------------------------------------
# 3) Lambda - simple handler exposed via API Gateway
# ----------------------------------------------------------------------------
module "lambda" {
  source            = "../../modules/lambda"
  name_prefix       = local.name_prefix
  source_dir        = "${path.module}/../../../lambda_src"
  raw_bucket_name   = module.s3.raw_bucket_name
  raw_bucket_arn    = module.s3.raw_bucket_arn
  step_function_arn = module.step_functions.state_machine_arn
}

# ----------------------------------------------------------------------------
# 4) VPC + subnets + NACL + IGW + NAT - hosts ALB and EC2
# ----------------------------------------------------------------------------
module "vpc" {
  source               = "../../modules/vpc"
  name_prefix          = local.name_prefix
  cidr_block           = var.vpc_cidr
  azs                  = local.azs
  public_subnet_cidrs  = var.public_subnet_cidrs
  private_subnet_cidrs = var.private_subnet_cidrs
}

# ----------------------------------------------------------------------------
# 5) ALB in front of EC2 (internal - reached via VPC link from API Gateway)
# ----------------------------------------------------------------------------
module "alb" {
  source                = "../../modules/alb"
  name_prefix           = local.name_prefix
  vpc_id                = module.vpc.vpc_id
  private_subnet_ids    = module.vpc.private_subnet_ids
  ec2_security_group_id = module.ec2.security_group_id
}

# ----------------------------------------------------------------------------
# 6) EC2 instance running the Spring Boot upload service
# ----------------------------------------------------------------------------
module "ec2" {
  source                = "../../modules/ec2"
  name_prefix           = local.name_prefix
  vpc_id                = module.vpc.vpc_id
  private_subnet_ids    = module.vpc.private_subnet_ids
  vpc_cidr              = var.vpc_cidr
  instance_type         = var.ec2_instance_type
  raw_bucket_name       = module.s3.raw_bucket_name
  artifacts_bucket_name = module.s3.artifacts_bucket_name
}

# Wire EC2 into the ALB target group (kept at root to avoid module cycle)
resource "aws_lb_target_group_attachment" "spring" {
  target_group_arn = module.alb.target_group_arn
  target_id        = module.ec2.instance_id
  port             = 8080
}

# ----------------------------------------------------------------------------
# 7) API Gateway - protected by Cognito, fronts both Lambda and EC2 (via VPC link)
# ----------------------------------------------------------------------------
module "api_gateway" {
  source                      = "../../modules/api_gateway"
  name_prefix                 = local.name_prefix
  lambda_invoke_arn           = module.lambda.invoke_arn
  lambda_function_name        = module.lambda.function_name
  cognito_user_pool_id        = module.cognito.user_pool_id
  cognito_user_pool_client_id = module.cognito.user_pool_client_id
  alb_listener_arn            = module.alb.listener_arn
  vpc_link_subnet_ids         = module.vpc.private_subnet_ids
  vpc_link_sg_id              = module.alb.alb_security_group_id
}

# ----------------------------------------------------------------------------
# 8) AWS Glue - workflow with 2 jobs (clean csv, csv->parquet) + catalog
# ----------------------------------------------------------------------------
module "glue" {
  source              = "../../modules/glue"
  name_prefix         = local.name_prefix
  raw_bucket_name     = module.s3.raw_bucket_name
  cleaned_bucket_name = module.s3.cleaned_bucket_name
  parquet_bucket_name = module.s3.parquet_bucket_name
  scripts_bucket_name = module.s3.artifacts_bucket_name
  script_clean_key    = "glue_scripts/job1_clean_csv.py"
  script_parquet_key  = "glue_scripts/job2_csv_to_parquet.py"
}

# ----------------------------------------------------------------------------
# 9) SageMaker - notebook (optional) + execution role for training
# ----------------------------------------------------------------------------
module "sagemaker" {
  source              = "../../modules/sagemaker"
  name_prefix         = local.name_prefix
  parquet_bucket_arn  = module.s3.parquet_bucket_arn
  parquet_bucket_name = module.s3.parquet_bucket_name
  models_bucket_arn   = module.s3.models_bucket_arn
  models_bucket_name  = module.s3.models_bucket_name
}

# ----------------------------------------------------------------------------
# 10) Step Functions - orchestrate Glue workflow then SageMaker training
# ----------------------------------------------------------------------------
module "step_functions" {
  source                = "../../modules/step_functions"
  name_prefix           = local.name_prefix
  glue_job1_name        = module.glue.job1_name
  glue_job2_name        = module.glue.job2_name
  sagemaker_role_arn    = module.sagemaker.execution_role_arn
  parquet_bucket_name   = module.s3.parquet_bucket_name
  models_bucket_name    = module.s3.models_bucket_name
  artifacts_bucket_name = module.s3.artifacts_bucket_name
  training_image        = var.sagemaker_training_image
}
