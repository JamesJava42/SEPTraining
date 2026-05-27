###############################################################################
# AWS Glue:
#   - Catalog database backed by the raw bucket (via crawler)
#   - Two PySpark jobs
#       job1: read raw csv, clean it, write cleaned csv -> cleaned bucket
#       job2: read cleaned csv, convert to parquet      -> parquet bucket
#   - Workflow chaining them
###############################################################################

data "aws_region" "current" {}
data "aws_caller_identity" "current" {}

# ---------------------------------------------------------------------------
# Glue IAM role
# ---------------------------------------------------------------------------
data "aws_iam_policy_document" "assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["glue.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "glue" {
  name               = "${var.name_prefix}-glue-role"
  assume_role_policy = data.aws_iam_policy_document.assume.json
}

resource "aws_iam_role_policy_attachment" "glue_service" {
  role       = aws_iam_role.glue.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSGlueServiceRole"
}

data "aws_iam_policy_document" "glue_s3" {
  statement {
    actions = [
      "s3:GetObject", "s3:PutObject", "s3:DeleteObject",
      "s3:ListBucket", "s3:GetBucketLocation"
    ]
    resources = [
      "arn:aws:s3:::${var.raw_bucket_name}",
      "arn:aws:s3:::${var.raw_bucket_name}/*",
      "arn:aws:s3:::${var.cleaned_bucket_name}",
      "arn:aws:s3:::${var.cleaned_bucket_name}/*",
      "arn:aws:s3:::${var.parquet_bucket_name}",
      "arn:aws:s3:::${var.parquet_bucket_name}/*",
      "arn:aws:s3:::${var.scripts_bucket_name}",
      "arn:aws:s3:::${var.scripts_bucket_name}/*"
    ]
  }
}

resource "aws_iam_role_policy" "glue_s3" {
  name   = "${var.name_prefix}-glue-s3"
  role   = aws_iam_role.glue.id
  policy = data.aws_iam_policy_document.glue_s3.json
}

# ---------------------------------------------------------------------------
# Catalog database + crawler over raw bucket
# ---------------------------------------------------------------------------
resource "aws_glue_catalog_database" "this" {
  name = replace("${var.name_prefix}-db", "-", "_")
}

resource "aws_glue_crawler" "raw" {
  name          = "${var.name_prefix}-raw-crawler"
  role          = aws_iam_role.glue.arn
  database_name = aws_glue_catalog_database.this.name

  s3_target {
    path = "s3://${var.raw_bucket_name}/"
  }

  schema_change_policy {
    update_behavior = "UPDATE_IN_DATABASE"
    delete_behavior = "LOG"
  }
}

# ---------------------------------------------------------------------------
# Upload Glue scripts as S3 objects from the local repo
# ---------------------------------------------------------------------------
resource "aws_s3_object" "script_clean" {
  bucket = var.scripts_bucket_name
  key    = var.script_clean_key
  source = "${path.module}/../../../glue_scripts/job1_clean_csv.py"
  etag   = filemd5("${path.module}/../../../glue_scripts/job1_clean_csv.py")
}

resource "aws_s3_object" "script_parquet" {
  bucket = var.scripts_bucket_name
  key    = var.script_parquet_key
  source = "${path.module}/../../../glue_scripts/job2_csv_to_parquet.py"
  etag   = filemd5("${path.module}/../../../glue_scripts/job2_csv_to_parquet.py")
}

# ---------------------------------------------------------------------------
# The two jobs
# ---------------------------------------------------------------------------
resource "aws_glue_job" "job1_clean" {
  name              = "${var.name_prefix}-job1-clean"
  role_arn          = aws_iam_role.glue.arn
  glue_version      = "4.0"
  number_of_workers = 2
  worker_type       = "G.1X"
  timeout           = 30

  command {
    name            = "glueetl"
    script_location = "s3://${var.scripts_bucket_name}/${var.script_clean_key}"
    python_version  = "3"
  }

  default_arguments = {
    "--RAW_BUCKET"     = var.raw_bucket_name
    "--CLEANED_BUCKET" = var.cleaned_bucket_name
    "--job-language"   = "python"
    "--enable-metrics" = "true"
  }
}

resource "aws_glue_job" "job2_parquet" {
  name              = "${var.name_prefix}-job2-parquet"
  role_arn          = aws_iam_role.glue.arn
  glue_version      = "4.0"
  number_of_workers = 2
  worker_type       = "G.1X"
  timeout           = 30

  command {
    name            = "glueetl"
    script_location = "s3://${var.scripts_bucket_name}/${var.script_parquet_key}"
    python_version  = "3"
  }

  default_arguments = {
    "--CLEANED_BUCKET" = var.cleaned_bucket_name
    "--PARQUET_BUCKET" = var.parquet_bucket_name
    "--job-language"   = "python"
    "--enable-metrics" = "true"
  }
}

# ---------------------------------------------------------------------------
# Workflow: job1 -> job2 (used when triggered by Step Functions / on demand)
# ---------------------------------------------------------------------------
resource "aws_glue_workflow" "this" {
  name = "${var.name_prefix}-workflow"
}

resource "aws_glue_trigger" "start" {
  name          = "${var.name_prefix}-trigger-start"
  type          = "ON_DEMAND"
  workflow_name = aws_glue_workflow.this.name
  actions {
    job_name = aws_glue_job.job1_clean.name
  }
}

resource "aws_glue_trigger" "after_job1" {
  name          = "${var.name_prefix}-trigger-job2"
  type          = "CONDITIONAL"
  workflow_name = aws_glue_workflow.this.name

  predicate {
    conditions {
      job_name = aws_glue_job.job1_clean.name
      state    = "SUCCEEDED"
    }
  }

  actions {
    job_name = aws_glue_job.job2_parquet.name
  }
}
