variable "aws_region" {
  description = "AWS region for all resources"
  type        = string
  default     = "us-east-1"
}

variable "project" {
  description = "Project name (used as prefix)"
  type        = string
  default     = "hw4"
}

variable "env" {
  description = "Environment name"
  type        = string
  default     = "dev"
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.20.0.0/16"
}

variable "public_subnet_cidrs" {
  description = "CIDR blocks for the public subnets (one per AZ)"
  type        = list(string)
  default     = ["10.20.1.0/24", "10.20.2.0/24"]
}

variable "private_subnet_cidrs" {
  description = "CIDR blocks for the private subnets (one per AZ)"
  type        = list(string)
  default     = ["10.20.11.0/24", "10.20.12.0/24"]
}

variable "ec2_instance_type" {
  description = "EC2 instance type for Spring Boot host"
  type        = string
  default     = "t3.small"
}

variable "cognito_callback_urls" {
  description = "Allowed callback URLs for Cognito hosted UI"
  type        = list(string)
  default     = ["http://localhost:3000/callback"]
}

variable "sagemaker_training_image" {
  description = "ECR URI for the SageMaker training container. Default: sagemaker-scikit-learn 1.2-1 in us-east-1."
  type        = string
  # See: https://github.com/aws/deep-learning-containers/blob/master/available_images.md
  default = "683313688378.dkr.ecr.us-east-1.amazonaws.com/sagemaker-scikit-learn:1.2-1-cpu-py3"
}
