###############################################################################
# SageMaker execution role used by:
#   - Training jobs launched from Step Functions
#   - The model + endpoint that serve predictions
###############################################################################

data "aws_iam_policy_document" "assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["sagemaker.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "exec" {
  name               = "${var.name_prefix}-sagemaker-role"
  assume_role_policy = data.aws_iam_policy_document.assume.json
}

resource "aws_iam_role_policy_attachment" "full" {
  role       = aws_iam_role.exec.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSageMakerFullAccess"
}

data "aws_iam_policy_document" "s3" {
  statement {
    actions = [
      "s3:GetObject", "s3:PutObject", "s3:ListBucket",
      "s3:DeleteObject", "s3:GetBucketLocation"
    ]
    resources = [
      var.parquet_bucket_arn,
      "${var.parquet_bucket_arn}/*",
      var.models_bucket_arn,
      "${var.models_bucket_arn}/*"
    ]
  }
}

resource "aws_iam_role_policy" "s3" {
  name   = "${var.name_prefix}-sagemaker-s3"
  role   = aws_iam_role.exec.id
  policy = data.aws_iam_policy_document.s3.json
}
