output "workflow_name" { value = aws_glue_workflow.this.name }
output "job1_name" { value = aws_glue_job.job1_clean.name }
output "job2_name" { value = aws_glue_job.job2_parquet.name }
output "database_name" { value = aws_glue_catalog_database.this.name }
output "crawler_name" { value = aws_glue_crawler.raw.name }
output "glue_role_arn" { value = aws_iam_role.glue.arn }
