###############################################################################
# Step Functions state machine:
#   1. Run Glue job1 (clean csv -> cleaned bucket)
#   2. Run Glue job2 (cleaned csv -> parquet bucket)
#   3. Submit a SageMaker training job
###############################################################################

data "aws_region" "current" {}
data "aws_caller_identity" "current" {}

# ---------------------------------------------------------------------------
# Training code tarball: built manually with `tar` and uploaded manually with `aws s3 cp`.
# Terraform just references the local file for the etag hash and the S3 key.
# ---------------------------------------------------------------------------
locals {
  sourcedir_tarball = "${path.module}/sourcedir.tar.gz"
}

resource "aws_s3_object" "training_code" {
  bucket = var.artifacts_bucket_name
  key    = "sagemaker/sourcedir.tar.gz"
  source = local.sourcedir_tarball
  etag   = filemd5(local.sourcedir_tarball)
}

# ---------------------------------------------------------------------------
# IAM role for Step Functions
# ---------------------------------------------------------------------------
data "aws_iam_policy_document" "assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["states.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "sfn" {
  name               = "${var.name_prefix}-sfn-role"
  assume_role_policy = data.aws_iam_policy_document.assume.json
}

data "aws_iam_policy_document" "sfn" {
  statement {
    actions = [
      "glue:StartJobRun", "glue:GetJobRun", "glue:GetJobRuns",
      "glue:BatchStopJobRun", "glue:StartWorkflowRun", "glue:GetWorkflowRun"
    ]
    resources = ["*"]
  }
  statement {
    actions = [
      "sagemaker:CreateTrainingJob", "sagemaker:DescribeTrainingJob",
      "sagemaker:StopTrainingJob", "sagemaker:AddTags", "sagemaker:ListTags",
      "sagemaker:CreateModel", "sagemaker:CreateEndpointConfig",
      "sagemaker:CreateEndpoint", "sagemaker:UpdateEndpoint",
      "sagemaker:DescribeEndpoint", "sagemaker:DescribeModel",
      "sagemaker:DescribeEndpointConfig"
    ]
    resources = ["*"]
  }
  statement {
    actions   = ["iam:PassRole"]
    resources = [var.sagemaker_role_arn]
  }
  statement {
    actions = [
      "events:PutTargets", "events:PutRule", "events:DescribeRule"
    ]
    resources = ["*"]
  }
  statement {
    actions = [
      "logs:CreateLogDelivery", "logs:GetLogDelivery", "logs:UpdateLogDelivery",
      "logs:DeleteLogDelivery", "logs:ListLogDeliveries", "logs:PutResourcePolicy",
      "logs:DescribeResourcePolicies", "logs:DescribeLogGroups",
      "logs:CreateLogStream", "logs:PutLogEvents"
    ]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "sfn" {
  name   = "${var.name_prefix}-sfn-inline"
  role   = aws_iam_role.sfn.id
  policy = data.aws_iam_policy_document.sfn.json
}

resource "aws_cloudwatch_log_group" "sfn" {
  name              = "/aws/sfn/${var.name_prefix}-state-machine"
  retention_in_days = 14
}

# ---------------------------------------------------------------------------
# State machine
# ---------------------------------------------------------------------------
locals {
  sourcedir_s3_uri = "s3://${var.artifacts_bucket_name}/${aws_s3_object.training_code.key}"

  definition = jsonencode({
    Comment = "Glue ETL then SageMaker training (sklearn parquet model)"
    StartAt = "RunGlueJob1Clean"
    States = {
      RunGlueJob1Clean = {
        Type     = "Task"
        Resource = "arn:aws:states:::glue:startJobRun.sync"
        Parameters = {
          JobName = var.glue_job1_name
          Arguments = {
            "--SOURCE_KEY.$" = "$.objectKey"
          }
        }
        ResultPath = "$.glueJob1Result"
        Next       = "RunGlueJob2Parquet"
        Retry = [{
          ErrorEquals     = ["States.ALL"]
          IntervalSeconds = 30
          MaxAttempts     = 2
          BackoffRate     = 2.0
        }]
      }
      RunGlueJob2Parquet = {
        Type     = "Task"
        Resource = "arn:aws:states:::glue:startJobRun.sync"
        Parameters = {
          JobName = var.glue_job2_name
        }
        ResultPath = "$.glueJob2Result"
        Next       = "StartSageMakerTraining"
      }
      StartSageMakerTraining = {
        Type     = "Task"
        Resource = "arn:aws:states:::sagemaker:createTrainingJob.sync"
        Parameters = {
          "TrainingJobName.$" = "States.Format('${var.name_prefix}-train-{}', $$.Execution.Name)"
          AlgorithmSpecification = {
            TrainingImage     = var.training_image
            TrainingInputMode = "File"
          }
          RoleArn = var.sagemaker_role_arn
          InputDataConfig = [{
            ChannelName = "train"
            DataSource = {
              S3DataSource = {
                S3DataType             = "S3Prefix"
                S3Uri                  = "s3://${var.parquet_bucket_name}/parquet/"
                S3DataDistributionType = "FullyReplicated"
              }
            }
            ContentType = "application/x-parquet"
          }]
          OutputDataConfig = {
            S3OutputPath = "s3://${var.models_bucket_name}/training-output/"
          }
          ResourceConfig = {
            InstanceCount  = 1
            InstanceType   = "ml.m5.large"
            VolumeSizeInGB = 10
          }
          StoppingCondition = {
            MaxRuntimeInSeconds = 1800
          }
          HyperParameters = {
            "sagemaker_program"             = "train.py"
            "sagemaker_submit_directory"    = local.sourcedir_s3_uri
            "sagemaker_region"              = data.aws_region.current.name
            "sagemaker_container_log_level" = "20"
            "n-estimators"                  = "100"
            "max-depth"                     = "12"
          }
        }
        ResultPath = "$.trainingResult"
        End        = true
      }
    }
  })
}

resource "aws_sfn_state_machine" "this" {
  name       = "${var.name_prefix}-state-machine"
  role_arn   = aws_iam_role.sfn.arn
  definition = local.definition

  logging_configuration {
    log_destination        = "${aws_cloudwatch_log_group.sfn.arn}:*"
    include_execution_data = true
    level                  = "ALL"
  }

  tracing_configuration {
    enabled = true
  }
}