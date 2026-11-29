# Terraform for S3 — SKILLS Reference

> A production‑quality reference for managing AWS S3 with Terraform. Covers buckets, policies, encryption, versioning, replication, static hosting, state backends, and CI‑grade conventions.

---

## Table of Contents

1. [Provider Setup](#1-provider-setup)
2. [Basic Bucket — Minimal](#2-basic-bucket--minimal)
3. [Production Bucket — Complete](#3-production-bucket--complete)
4. [S3 as Terraform State Backend](#4-s3-as-terraform-state-backend)
5. [Bucket Policies & ACLs](#5-bucket-policies--acls)
6. [Static Website Hosting](#6-static-website-hosting)
7. [Encryption](#7-encryption)
8. [Versioning & Lifecycle Rules](#8-versioning--lifecycle-rules)
9. [Cross‑Region Replication (CRR)](#9-cross-region-replication-crr)
10. [S3 Bucket Keys & Object Lambda](#10-s3-bucket-keys--object-lambda)
11. [Object Management](#11-object-management)
12. [Data Sources & Referencing Existing Buckets](#12-data-sources--referencing-existing-buckets)
13. [CI / Pipeline Integration](#13-ci--pipeline-integration)
14. [Best Practices Checklist](#14-best-practices-checklist)
15. [Troubleshooting](#15-troubleshooting)

---

## 1. Provider Setup

```hcl
terraform {
  required_version = ">= 1.6"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}
```

> **Tip:** Always pin the provider version to avoid unexpected diffs. Use `~>` for minor‑version stability.

---

## 2. Basic Bucket — Minimal

A bucket with **no public access** — the default starting point.

```hcl
resource "aws_s3_bucket" "this" {
  bucket = var.bucket_name

  force_destroy = false         # prevents accidental data loss
  tags          = var.tags
}
```

```hcl
# Block all public access by default
resource "aws_s3_bucket_public_access_block" "this" {
  bucket = aws_s3_bucket.this.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}
```

| Input | Purpose |
|---|---|
| `var.bucket_name` | Globally unique name (DNS‑compatible) |
| `var.tags` | Map of tags applied to every S3 resource |

---

## 3. Production Bucket — Complete

A hardened bucket with encryption, versioning, logging, and lifecycle rules.

```hcl
locals {
  name_prefix = "myapp-${var.environment}"
}

resource "aws_s3_bucket" "prod" {
  bucket = "${local.name_prefix}-data"

  force_destroy = var.environment == "dev" # only dev allows force destroy
  tags         = var.tags
}

# ── Public access block ────────────────────────────────────
resource "aws_s3_bucket_public_access_block" "prod" {
  bucket = aws_s3_bucket.prod.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# ── Versioning ─────────────────────────────────────────────
resource "aws_s3_bucket_versioning" "prod" {
  bucket = aws_s3_bucket.prod.id
  versioning_configuration {
    status = "Enabled"
    # mfa_delete = "Enabled"   # uncomment for extra protection
  }
}

# ── Server‑side encryption ─────────────────────────────────
resource "aws_s3_bucket_server_side_encryption_configuration" "prod" {
  bucket = aws_s3_bucket.prod.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = var.kms_key_arn  # omit for AES256
    }
    bucket_key_enabled = true              # reduces KMS cost
  }
}

# ── Lifecycle — tier & expire ──────────────────────────────
resource "aws_s3_bucket_lifecycle_configuration" "prod" {
  bucket = aws_s3_bucket.prod.id

  rule {
    id     = "expire-noncurrent"
    status = "Enabled"

    filter {}   # applies to whole bucket

    noncurrent_version_expiration {
      noncurrent_days = 90
    }

    transition {
      days          = 30
      storage_class = "STANDARD_IA"
    }
    transition {
      days          = 90
      storage_class = "GLACIER"
    }
    expiration {
      days = 365
    }
  }
}

# ── Access logging (same‑region target bucket) ─────────────
resource "aws_s3_bucket_logging" "prod" {
  bucket = aws_s3_bucket.prod.id

  target_bucket = var.log_bucket_id
  target_prefix = "s3-access/${local.name_prefix}/"
}

# ── Object ownership ───────────────────────────────────────
resource "aws_s3_bucket_ownership_controls" "prod" {
  bucket = aws_s3_bucket.prod.id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}
```

### Hardening rules applied

| Feature | Why |
|---|---|
| `BucketOwnerEnforced` | ACLs disabled — policy‑only access control |
| `aws:kms` / `AES256` | Data encrypted at rest by default |
| `bucket_key_enabled` | Lowers KMS request cost |
| Lifecycle transitions | Saves costs automatically |
| `force_destroy` guarded | `true` only in ephemeral environments |

---

## 4. S3 as Terraform State Backend

A **dedicated** bucket with DynamoDB locking — the standard for team workflows.

```hcl
# backend.tf — called from the root module
resource "aws_s3_bucket" "tfstate" {
  bucket = "${var.org}-terraform-state-${var.environment}"
  force_destroy = false

  tags = merge(var.tags, {
    Name = "Terraform State Backend"
  })
}

resource "aws_s3_bucket_versioning" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id
  versioning_configuration { status = "Enabled" }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# ── DynamoDB for state locking ─────────────────────────────
resource "aws_dynamodb_table" "tfstate_locks" {
  name         = "${var.org}-terraform-locks-${var.environment}"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "LockID"

  attribute {
    name = "LockID"
    type = "S"
  }

  tags = merge(var.tags, {
    Name = "Terraform State Lock Table"
  })
}
```

### Usage in the child project

```hcl
# backend.tf in child repo (no interpolation allowed here)
terraform {
  backend "s3" {
    bucket         = "myorg-terraform-state-prod"
    key            = "network/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "myorg-terraform-locks-prod"
    encrypt        = true
  }
}
```

> **Important:** The `backend` block cannot use variables — every value must be a literal string or use a **partial config** that is filled at `terraform init -backend-config=...`.

---

## 5. Bucket Policies & ACLs

### IAM‑style resource policy

```hcl
data "aws_iam_policy_document" "bucket_policy" {
  statement {
    sid    = "DenyInsecureConnections"
    effect = "Deny"

    principals {
      type        = "AWS"
      identifiers = ["*"]
    }

    actions = ["s3:*"]

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }

    resources = [
      aws_s3_bucket.prod.arn,
      "${aws_s3_bucket.prod.arn}/*",
    ]
  }
}

resource "aws_s3_bucket_policy" "prod" {
  bucket = aws_s3_bucket.prod.id
  policy = data.aws_iam_policy_document.bucket_policy.json
}
```

### Cross‑account read‑only access

```hcl
data "aws_iam_policy_document" "cross_account_read" {
  statement {
    effect = "Allow"
    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${var.consumer_account_id}:root"]
    }
    actions = [
      "s3:GetObject",
      "s3:ListBucket",
    ]
    resources = [
      aws_s3_bucket.prod.arn,
      "${aws_s3_bucket.prod.arn}/*",
    ]
  }
}
```

### ACL‑legacy (avoid when possible)

Prefer `BucketOwnerEnforced` (no ACLs). Only use ACLs if you must grant access to a pre‑2015 AWS account or a service that cannot use policies:

```hcl
resource "aws_s3_bucket_acl" "legacy" {
  bucket = aws_s3_bucket.example.id
  acl    = "log-delivery-write"
}
```

---

## 6. Static Website Hosting

```hcl
resource "aws_s3_bucket" "website" {
  bucket = var.site_domain  # e.g. "www.example.com"
}

resource "aws_s3_bucket_public_access_block" "website" {
  bucket = aws_s3_bucket.website.id
  block_public_acls       = false
  block_public_policy     = false
  ignore_public_acls      = false
  restrict_public_buckets = false
}

resource "aws_s3_bucket_policy" "website" {
  bucket = aws_s3_bucket.website.id
  policy = data.aws_iam_policy_document.website_policy.json
}

data "aws_iam_policy_document" "website_policy" {
  statement {
    principals {
      type        = "AWS"
      identifiers = ["*"]
    }
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.website.arn}/*"]
  }
}

resource "aws_s3_bucket_website_configuration" "website" {
  bucket = aws_s3_bucket.website.id

  index_document { suffix = "index.html" }
  error_document { key    = "error.html" }

  # Optional: routing rules
  # routing_rules = <<EOF
  # [{"Condition":{"KeyPrefixEquals":"docs/"},"Redirect":{"ReplaceKeyPrefixWith":""}}]
  # EOF
}
```

### With CloudFront (recommended)

```hcl
resource "aws_cloudfront_distribution" "cdn" {
  enabled             = true
  aliases             = [var.site_domain]
  default_root_object = "index.html"

  origin {
    domain_name = aws_s3_bucket.website.bucket_regional_domain_name
    origin_id   = "S3-${aws_s3_bucket.website.id}"

    s3_origin_config {
      origin_access_identity = aws_cloudfront_origin_access_identity.oai.cloudfront_access_identity_path
    }
  }

  default_cache_behavior {
    target_origin_id       = "S3-${aws_s3_bucket.website.id}"
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["GET", "HEAD"]
    cached_methods         = ["GET", "HEAD"]

    forwarded_values {
      query_string = false
      cookies      { forward = "none" }
    }
  }

  viewer_certificate {
    acm_certificate_arn      = var.cert_arn
    ssl_support_method       = "sni-only"
    minimum_protocol_version = "TLSv1.2_2021"
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }
}

resource "aws_cloudfront_origin_access_identity" "oai" {}
```

---

## 7. Encryption

### AES256 (SSE‑S3)

```hcl
resource "aws_s3_bucket_server_side_encryption_configuration" "aes" {
  bucket = aws_s3_bucket.this.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}
```

### KMS (SSE‑KMS)

```hcl
resource "aws_kms_key" "s3" {
  description             = "KMS key for S3 bucket ${var.bucket_name}"
  deletion_window_in_days = 7
  enable_key_rotation     = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "kms" {
  bucket = aws_s3_bucket.this.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.s3.arn
    }
    bucket_key_enabled = true
  }
}
```

> **Choose AES256** when you don't need audit trails / key rotation control.  
> **Choose KMS** when you need separate key permissions, cross‑account access, or detailed CloudTrail events.

### Require encryption via policy

```hcl
condition {
  test     = "Null"
  variable = "s3:x-amz-server-side-encryption"
  values   = ["false"]        # denies unencrypted PUTs
}
```

---

## 8. Versioning & Lifecycle Rules

### Versioning

```hcl
resource "aws_s3_bucket_versioning" "this" {
  bucket = aws_s3_bucket.this.id
  versioning_configuration {
    status = "Enabled"
  }
}
```

States: `"Enabled"` | `"Suspended"` — once enabled, you can only suspend, never fully disable.

### Lifecycle — full example

```hcl
resource "aws_s3_bucket_lifecycle_configuration" "this" {
  bucket = aws_s3_bucket.this.id

  rule {
    id     = "logs-auto-delete"
    status = "Enabled"
    filter {
      prefix = "logs/"
    }

    expiration {
      days = 30
    }
  }

  rule {
    id     = "abort-incomplete-multipart"
    status = "Enabled"
    filter {}   # whole bucket

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  rule {
    id     = "deep-archive-noncurrent"
    status = "Enabled"
    filter {}
    noncurrent_version_transition {
      noncurrent_days = 30
      storage_class   = "DEEP_ARCHIVE"
    }
    noncurrent_version_expiration {
      noncurrent_days = 180
    }
  }
}
```

**Storage classes**: `STANDARD_IA`, `ONEZONE_IA`, `GLACIER`, `DEEP_ARCHIVE`, `INTELLIGENT_TIERING`.

---

## 9. Cross‑Region Replication (CRR)

Requires **versioning enabled** on both source and destination.

```hcl
resource "aws_s3_bucket" "source" {
  bucket = "app-data-primary"
}

resource "aws_s3_bucket_versioning" "source" {
  bucket = aws_s3_bucket.source.id
  versioning_configuration { status = "Enabled" }
}

resource "aws_s3_bucket" "replica" {
  provider = aws.replica
  bucket   = "app-data-secondary"
}

resource "aws_s3_bucket_versioning" "replica" {
  provider = aws.replica
  bucket   = aws_s3_bucket.replica.id
  versioning_configuration { status = "Enabled" }
}

data "aws_iam_policy_document" "replication" {
  statement {
    effect = "Allow"
    actions = [
      "s3:GetReplicationConfiguration",
      "s3:ListBucket",
    ]
    resources = [aws_s3_bucket.source.arn]
  }
  statement {
    effect = "Allow"
    actions = [
      "s3:ReplicateObject",
      "s3:ReplicateDelete",
      "s3:ReplicateTags",
    ]
    resources = ["${aws_s3_bucket.replica.arn}/*"]
  }
}

resource "aws_iam_role" "replication" {
  name = "s3-crr-${var.environment}"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = { Service = "s3.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "replication" {
  role   = aws_iam_role.replication.name
  policy = data.aws_iam_policy_document.replication.json
}

resource "aws_s3_bucket_replication_configuration" "source" {
  bucket = aws_s3_bucket.source.id
  role   = aws_iam_role.replication.arn

  rule {
    id     = "crr-all"
    status = "Enabled"
    filter {}

    destination {
      bucket        = aws_s3_bucket.replica.arn
      storage_class = "STANDARD_IA"
    }

    delete_marker_replication { status = "Enabled" }
  }
}
```

---

## 10. S3 Bucket Keys & Object Lambda

### Bucket Keys (reduce KMS cost)

```hcl
rule {
  apply_server_side_encryption_by_default {
    sse_algorithm     = "aws:kms"
    kms_master_key_id = aws_kms_key.s3.arn
  }
  bucket_key_enabled = true     # <── this one
}
```

### Object Lambda (transform data on read)

```hcl
resource "aws_s3_bucket" "source" {
  bucket = "raw-data"
}

resource "aws_s3_object_lambda_access_point" "transformed" {
  name = "transformed-data"
  bucket = aws_s3_bucket.source.id

  configuration {
    supporting_access_point = aws_s3_access_point.source.arn
    transformation_configuration {
      actions = ["s3:GetObject"]
      content_transformation {
        aws_lambda {
          function_arn = aws_lambda_function.transform.arn
        }
      }
    }
  }
}
```

---

## 11. Object Management

### Upload files

```hcl
resource "aws_s3_object" "app" {
  bucket = aws_s3_bucket.prod.id
  key    = "app/v1.2.3.zip"
  source = "${path.module}/dist/app.zip"
  etag   = filemd5("${path.module}/dist/app.zip")
}
```

### Upload directory (terraform ≥ 1.10)

```hcl
locals {
  content_types = {
    ".html" = "text/html"
    ".css"  = "text/css"
    ".js"   = "application/javascript"
    ".png"  = "image/png"
    ".ico"  = "image/x-icon"
  }
}

resource "aws_s3_object" "website_files" {
  for_each = fileset("${path.module}/build", "**/*")

  bucket       = aws_s3_bucket.website.id
  key          = each.value
  source       = "${path.module}/build/${each.value}"
  content_type = lookup(local.content_types, regex("\\.[^.]+$", each.value), "application/octet-stream")
  etag         = filemd5("${path.module}/build/${each.value}")
}
```

### Object tags

```hcl
resource "aws_s3_object" "tagged" {
  bucket = aws_s3_bucket.prod.id
  key    = "reports/daily.csv"
  source = "data/daily.csv"
  tags   = var.tags
}
```

---

## 12. Data Sources & Referencing Existing Buckets

```hcl
# Fetch existing bucket by name
data "aws_s3_bucket" "existing" {
  bucket = "already-created-bucket"
}

# Output the ARN
output "bucket_arn" {
  value = data.aws_s3_bucket.existing.arn
}
```

> **Note:** The `aws_s3_bucket` data source returns only `arn`, `bucket_domain_name`, `bucket_regional_domain_name`, `hosted_zone_id`, `id`, `region`, and `tags`. For encryption or versioning state, use the matching data source:

```hcl
data "aws_s3_bucket_versioning" "existing" {
  bucket = data.aws_s3_bucket.existing.id
}
```

---

## 13. CI / Pipeline Integration

### GitHub Actions — Sync to S3 & invalidate CloudFront

```yaml
# .github/workflows/deploy.yml
name: Deploy to S3
on:
  push:
    branches: [main]

permissions:
  id-token: write
  contents: read

jobs:
  deploy:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - name: Configure AWS credentials (OIDC)
        uses: aws-actions/configure-aws-credentials@v4
        with:
          role-to-assume: arn:aws:iam::123456789012:role/github-actions-s3-deploy
          aws-region: us-east-1

      - name: Sync to S3
        run: |
          aws s3 sync ./build s3://my-bucket/ --delete

      - name: Invalidate CloudFront
        run: |
          aws cloudfront create-invalidation \
            --distribution-id EXXXXXXXXXXXXX \
            --paths "/*"
```

### Terraform apply in CI

```yaml
      - name: Terraform Init & Apply
        run: |
          terraform init -backend-config="key=${{ github.workflow }}/${{ github.ref_name }}.tfstate"
          terraform validate
          terraform apply -auto-approve
```

---

## 14. Best Practices Checklist

| # | Rule | Implementation |
|---|---|---|
| 1 | **Block public access** | `aws_s3_bucket_public_access_block` on every data bucket |
| 2 | **Enable encryption** | SSE‑S3 (AES256) at minimum; KMS for compliance |
| 3 | **Enable versioning** | Required for replication, state backends, and rollback |
| 4 | **Ownership controls** | `BucketOwnerEnforced` — disable ACLs |
| 5 | **Lifecycle rules** | Transition old data, expire incomplete uploads |
| 6 | **Force destroy guard** | `true` only in dev / ephemeral environments |
| 7 | **Tags on everything** | Enables cost tracking and resource discovery |
| 8 | **Use OIDC in CI** | Never hardcode AWS keys in pipelines |
| 9 | **Bucket keys with KMS** | Reduces KMS `GenerateDataKey` costs ~99 % |
| 10 | **Separate state bucket** | One bucket per org, one key per workspace |
| 11 | **DynamoDB locking** | Pair with state bucket to prevent concurrent corruption |
| 12 | **Deny HTTP** | Bucket policy `Deny` when `aws:SecureTransport` is `false` |
| 13 | **Prefer `bucket_regional_domain_name`** | Faster, avoids DNS redirect |
| 14 | **Naming convention** | `{org}-{app}-{env}-{purpose}` — e.g. `acme-web-prod-logs` |

---

## 15. Troubleshooting

| Problem | Likely cause | Fix |
|---|---|---|
| `BucketAlreadyOwnedByYou` | Previous `terraform destroy` left S3 bucket | `terraform import aws_s3_bucket.<name> <bucket-name>` |
| `AccessDenied` during `terraform apply` | Missing `s3:PutBucketPolicy` / KMS permissions | Add to the IAM role or user |
| Versioning configuration error | `aws_s3_bucket_versioning` missing or conflicted | Run `terraform apply -replace=aws_s3_bucket_versioning.this` |
| `InvalidBucketName` | Name contains uppercase or underscores | Use only lowercase letters, numbers, hyphens, and dots |
| S3 sync very slow / huge `for_each` | Too many small files | Consider `aws s3 sync` outside Terraform, or archive first |
| `BucketNotEmpty` on destroy | Objects / versions still present | Set `force_destroy = true`, or empty with `aws s3 rm` first |
| Invalidation not taking effect | CloudFront cached old objects | Invalidate `/*` or use versioned object keys |

---

### Quick Reference: Resource Map

| Purpose | Resource |
|---|---|
| Bucket definition | `aws_s3_bucket` |
| Public access block | `aws_s3_bucket_public_access_block` |
| Versioning | `aws_s3_bucket_versioning` |
| Encryption | `aws_s3_bucket_server_side_encryption_configuration` |
| Lifecycle | `aws_s3_bucket_lifecycle_configuration` |
| Bucket policy | `aws_s3_bucket_policy` |
| ACL | `aws_s3_bucket_acl` |
| Ownership | `aws_s3_bucket_ownership_controls` |
| Static website | `aws_s3_bucket_website_configuration` |
| Cross‑region replication | `aws_s3_bucket_replication_configuration` |
| Logging | `aws_s3_bucket_logging` |
| Object upload | `aws_s3_object` |
| Object Lambda access point | `aws_s3_object_lambda_access_point` |
| CORS | `aws_s3_bucket_cors_configuration` |
| Notification (SNS/SQS/Lambda) | `aws_s3_bucket_notification` |
| Intelligent‑Tiering | `aws_s3_bucket_intelligent_tiering_configuration` |