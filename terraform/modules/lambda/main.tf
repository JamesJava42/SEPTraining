###############################################################################
# Lambda that:
#  - is exposed via API Gateway (GET /ping) for the basic api-gw + lambda demo
#  - is triggered by raw bucket s3:ObjectCreated:* events
#  - on s3 event, starts the Step Functions state machine with the new object key
###############################################################################

# ---------------------------------------------------------------------------
# IAM role for the lambda
# ---------------------------------------------------------------------------
data "aws_iam_policy_document" "assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "lambda" {
  name               = "${var.name_prefix}-lambda-role"
  assume_role_policy = data.aws_iam_policy_document.assume.json
}

resource "aws_iam_role_policy_attachment" "basic" {
  role       = aws_iam_role.lambda.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

data "aws_iam_policy_document" "inline" {
  statement {
    actions = [
      "s3:GetObject",
      "s3:ListBucket",
      "s3:HeadObject"
    ]
    resources = [
      var.raw_bucket_arn,
      "${var.raw_bucket_arn}/*"
    ]
  }
  statement {
    actions   = ["states:StartExecution"]
    resources = [var.step_function_arn]
  }
}

resource "aws_iam_role_policy" "inline" {
  name   = "${var.name_prefix}-lambda-inline"
  role   = aws_iam_role.lambda.id
  policy = data.aws_iam_policy_document.inline.json
}

# ---------------------------------------------------------------------------
# Package source code
# ---------------------------------------------------------------------------
data "archive_file" "zip" {
  type        = "zip"
  source_dir  = var.source_dir
  output_path = "${path.module}/lambda_package.zip"
}

resource "aws_cloudwatch_log_group" "lambda" {
  name              = "/aws/lambda/${var.name_prefix}-handler"
  retention_in_days = 14
}

resource "aws_lambda_function" "this" {
  function_name    = "${var.name_prefix}-handler"
  role             = aws_iam_role.lambda.arn
  filename         = data.archive_file.zip.output_path
  source_code_hash = data.archive_file.zip.output_base64sha256
  handler          = "handler.lambda_handler"
  runtime          = "python3.11"
  timeout          = 30
  memory_size      = 256

  environment {
    variables = {
      STATE_MACHINE_ARN = var.step_function_arn
      RAW_BUCKET        = var.raw_bucket_name
    }
  }

  depends_on = [
    aws_iam_role_policy.inline,
    aws_cloudwatch_log_group.lambda
  ]
}

# ---------------------------------------------------------------------------
# S3 -> Lambda wiring (object created in raw bucket triggers the lambda)
# ---------------------------------------------------------------------------
resource "aws_lambda_permission" "from_s3" {
  statement_id  = "AllowS3Invoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.this.function_name
  principal     = "s3.amazonaws.com"
  source_arn    = var.raw_bucket_arn
}

resource "aws_s3_bucket_notification" "raw" {
  bucket = var.raw_bucket_name

  lambda_function {
    lambda_function_arn = aws_lambda_function.this.arn
    events              = ["s3:ObjectCreated:*"]
    filter_suffix       = ".csv"
  }

  depends_on = [aws_lambda_permission.from_s3]
}

# ---------------------------------------------------------------------------
# API Gateway invoke permission (so APIGW can call this lambda)
# ---------------------------------------------------------------------------
resource "aws_lambda_permission" "from_apigw" {
  statement_id  = "AllowAPIGatewayInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.this.function_name
  principal     = "apigateway.amazonaws.com"
}
