variable "name_prefix" { type = string }
variable "vpc_id" { type = string }
variable "private_subnet_ids" { type = list(string) }
variable "vpc_cidr" { type = string }
variable "instance_type" { type = string }
variable "raw_bucket_name" { type = string }
variable "artifacts_bucket_name" { type = string }
