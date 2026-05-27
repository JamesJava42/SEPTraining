aws_region = "us-east-1"
project    = "hw4"
env        = "dev"

vpc_cidr             = "10.20.0.0/16"
public_subnet_cidrs  = ["10.20.1.0/24", "10.20.2.0/24"]
private_subnet_cidrs = ["10.20.11.0/24", "10.20.12.0/24"]

ec2_instance_type = "t3.small"

cognito_callback_urls = ["http://localhost:3000/callback"]
