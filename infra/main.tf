# Infrastructure de NexaNotes sur AWS (version corrigee apres audit)
terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = "eu-west-3"
}

variable "admin_cidr" {
  description = "CIDR autorise pour l'administration SSH (IP du bastion ou du VPN, en /32)"
  type        = string
  default     = "203.0.113.10/32"
}

variable "https_egress_cidr" {
  description = "CIDR vers lequel le trafic HTTPS sortant est autorise"
  type        = string
  default     = "10.0.0.0/16"
}

data "aws_caller_identity" "current" {}

# ---------------------------------------------------------------------------
# Cle KMS (chiffrement du bucket exports)
# ---------------------------------------------------------------------------
resource "aws_kms_key" "exports" {
  description         = "Chiffrement du bucket exports"
  enable_key_rotation = true

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "EnableRootAccountPermissions"
      Effect    = "Allow"
      Principal = { AWS = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root" }
      Action    = "kms:*"
      Resource  = "*"
    }]
  })
}

# ---------------------------------------------------------------------------
# Bucket des exports de notes
# ---------------------------------------------------------------------------
resource "aws_s3_bucket" "exports" {
  #checkov:skip=CKV_AWS_144:replication inter-regions hors perimetre (bucket de demonstration)
  #checkov:skip=CKV2_AWS_62:aucune notification d'evenement necessaire
  bucket = "nexanotes-exports-demo"
}

resource "aws_s3_bucket_public_access_block" "exports" {
  bucket                  = aws_s3_bucket.exports.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "exports" {
  bucket = aws_s3_bucket.exports.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "exports" {
  bucket = aws_s3_bucket.exports.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.exports.arn
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "exports" {
  bucket = aws_s3_bucket.exports.id
  rule {
    id     = "expire-old-versions"
    status = "Enabled"
    filter {}
    noncurrent_version_expiration {
      noncurrent_days = 90
    }
    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

resource "aws_s3_bucket_logging" "exports" {
  bucket        = aws_s3_bucket.exports.id
  target_bucket = aws_s3_bucket.logs.id
  target_prefix = "exports/"
}

# ---------------------------------------------------------------------------
# Bucket de journaux d'acces
# ---------------------------------------------------------------------------
resource "aws_s3_bucket" "logs" {
  #checkov:skip=CKV_AWS_18:bucket de destination des journaux, pas de journalisation recursive
  #checkov:skip=CKV_AWS_145:S3 ne supporte pas SSE-KMS sur un bucket de destination de journaux (SSE-S3 utilise)
  #checkov:skip=CKV_AWS_144:replication inter-regions hors perimetre (bucket de demonstration)
  #checkov:skip=CKV2_AWS_62:aucune notification d'evenement necessaire
  bucket = "nexanotes-exports-logs-demo"
}

resource "aws_s3_bucket_public_access_block" "logs" {
  bucket                  = aws_s3_bucket.logs.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "logs" {
  bucket = aws_s3_bucket.logs.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "logs" {
  bucket = aws_s3_bucket.logs.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "logs" {
  bucket = aws_s3_bucket.logs.id
  rule {
    id     = "expire-logs"
    status = "Enabled"
    filter {}
    expiration {
      days = 365
    }
    noncurrent_version_expiration {
      noncurrent_days = 30
    }
    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

data "aws_iam_policy_document" "logs" {
  statement {
    sid       = "S3ServerAccessLogsPolicy"
    effect    = "Allow"
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.logs.arn}/exports/*"]

    principals {
      type        = "Service"
      identifiers = ["logging.s3.amazonaws.com"]
    }
    condition {
      test     = "ArnLike"
      variable = "aws:SourceArn"
      values   = [aws_s3_bucket.exports.arn]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }
}

resource "aws_s3_bucket_policy" "logs" {
  bucket = aws_s3_bucket.logs.id
  policy = data.aws_iam_policy_document.logs.json
}

# ---------------------------------------------------------------------------
# Groupe de securite de la machine d'administration
# ---------------------------------------------------------------------------
resource "aws_security_group" "admin" {
  #checkov:skip=CKV2_AWS_5:groupe de securite utilise par des ressources definies hors de ce module
  name        = "nexanotes-admin"
  description = "Acces administration"

  ingress {
    description = "SSH depuis l'IP d'administration"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.admin_cidr]
  }

  egress {
    description = "HTTPS sortant uniquement"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [var.https_egress_cidr]
  }
}