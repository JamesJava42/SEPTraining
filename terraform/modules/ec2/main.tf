###############################################################################
# EC2 instance in a private subnet that runs the Spring Boot upload service.
# user_data:
#   - installs Java 17 (Amazon Corretto)
#   - pulls upload-service.jar from the artifacts bucket
#   - starts it as a systemd unit listening on :8080
###############################################################################

data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]
  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }
}

# ---------------------------------------------------------------------------
# Security group - opened to traffic from ALB by a rule in the ALB module
# ---------------------------------------------------------------------------
resource "aws_security_group" "ec2" {
  name        = "${var.name_prefix}-ec2-sg"
  description = "Spring Boot EC2 host"
  vpc_id      = var.vpc_id

  # ALB -> 8080 rule is added by the ALB module to avoid duplicate management

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
    description = "All egress (S3, Cognito, package repos)"
  }

  tags = { Name = "${var.name_prefix}-ec2-sg" }
}

# ---------------------------------------------------------------------------
# IAM role - lets the instance: read jar from artifacts, write to raw bucket
# Also includes SSM core so we can SSM-session-manager into it w/o ssh key
# ---------------------------------------------------------------------------
data "aws_iam_policy_document" "assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "ec2" {
  name               = "${var.name_prefix}-ec2-role"
  assume_role_policy = data.aws_iam_policy_document.assume.json
}

resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.ec2.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

data "aws_iam_policy_document" "ec2_inline" {
  # Read the jar from artifacts
  statement {
    actions = ["s3:GetObject", "s3:ListBucket"]
    resources = [
      "arn:aws:s3:::${var.artifacts_bucket_name}",
      "arn:aws:s3:::${var.artifacts_bucket_name}/*"
    ]
  }
  # Generate pre-signed PUT urls for the raw bucket
  statement {
    actions = [
      "s3:PutObject",
      "s3:GetObject",
      "s3:ListBucket",
      "s3:GetBucketLocation"
    ]
    resources = [
      "arn:aws:s3:::${var.raw_bucket_name}",
      "arn:aws:s3:::${var.raw_bucket_name}/*"
    ]
  }
}

resource "aws_iam_role_policy" "ec2_inline" {
  name   = "${var.name_prefix}-ec2-inline"
  role   = aws_iam_role.ec2.id
  policy = data.aws_iam_policy_document.ec2_inline.json
}

resource "aws_iam_instance_profile" "ec2" {
  name = "${var.name_prefix}-ec2-profile"
  role = aws_iam_role.ec2.name
}

# ---------------------------------------------------------------------------
# user_data: bootstrap Java + the Spring Boot jar
# ---------------------------------------------------------------------------
locals {
  user_data = <<-EOT
    #!/bin/bash
    set -euo pipefail
    exec > /var/log/user-data.log 2>&1

    dnf update -y
    dnf install -y java-17-amazon-corretto-headless aws-cli

    mkdir -p /opt/upload
    cd /opt/upload

    # Pull the jar (assumes jar uploaded to artifacts bucket prior to deploy)
    aws s3 cp s3://${var.artifacts_bucket_name}/upload-service.jar /opt/upload/upload-service.jar || \
      echo "WARNING: jar not yet uploaded - retry after pushing it"

    cat > /etc/systemd/system/upload.service <<'UNIT'
    [Unit]
    Description=Spring Boot upload service
    After=network.target

    [Service]
    User=ec2-user
    WorkingDirectory=/opt/upload
    Environment=AWS_REGION=${data.aws_region.current.name}
    Environment=RAW_BUCKET=${var.raw_bucket_name}
    Environment=SERVER_PORT=8080
    ExecStart=/usr/bin/java -jar /opt/upload/upload-service.jar
    Restart=always
    RestartSec=10

    [Install]
    WantedBy=multi-user.target
    UNIT

    systemctl daemon-reload
    systemctl enable upload.service
    systemctl start upload.service || echo "upload.service not started - check jar"
  EOT
}

data "aws_region" "current" {}

# ---------------------------------------------------------------------------
# The instance itself (private subnet[0])
# ---------------------------------------------------------------------------
resource "aws_instance" "this" {
  ami                    = data.aws_ami.al2023.id
  instance_type          = var.instance_type
  subnet_id              = var.private_subnet_ids[0]
  vpc_security_group_ids = [aws_security_group.ec2.id]
  iam_instance_profile   = aws_iam_instance_profile.ec2.name
  user_data              = local.user_data

  metadata_options {
    http_tokens   = "required"
    http_endpoint = "enabled"
  }

  tags = { Name = "${var.name_prefix}-upload-ec2" }
}
