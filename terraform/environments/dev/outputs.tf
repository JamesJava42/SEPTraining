output "api_gateway_invoke_url" {
  description = "Base invoke URL for the deployed API stage"
  value       = module.api_gateway.invoke_url
}

output "cognito_user_pool_id" {
  value = module.cognito.user_pool_id
}

output "cognito_user_pool_client_id" {
  value = module.cognito.user_pool_client_id
}

output "cognito_hosted_ui_domain" {
  value = module.cognito.hosted_ui_domain
}

output "raw_bucket" {
  value = module.s3.raw_bucket_name
}

output "cleaned_bucket" {
  value = module.s3.cleaned_bucket_name
}

output "parquet_bucket" {
  value = module.s3.parquet_bucket_name
}

output "models_bucket" {
  value = module.s3.models_bucket_name
}

output "artifacts_bucket" {
  value = module.s3.artifacts_bucket_name
}

output "vpc_id" {
  value = module.vpc.vpc_id
}

output "private_subnet_ids" {
  value = module.vpc.private_subnet_ids
}

output "alb_dns_name" {
  value = module.alb.alb_dns_name
}

output "ec2_instance_id" {
  value = module.ec2.instance_id
}

output "state_machine_arn" {
  value = module.step_functions.state_machine_arn
}

output "glue_workflow_name" {
  value = module.glue.workflow_name
}

output "sagemaker_execution_role_arn" {
  value = module.sagemaker.execution_role_arn
}
