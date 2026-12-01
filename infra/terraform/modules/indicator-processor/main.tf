# Procesamiento asíncrono de los Excel de indicadores (S3 + Lambda):
#
#   API (ECS) --PutObject--> s3://bucket/uploads/*.xlsx --ObjectCreated--> Lambda (.NET 8)
#   Lambda --PutObject--> s3://bucket/processed/{programa}/{sección}.json <--GetObject-- API (panel)
#
# El bucket se crea con un stack de CloudFormation gestionado por Terraform: el recurso aws_s3_bucket
# siempre lee la configuración de Object Lock y el rol del Learner Lab tiene denegado
# s3:GetBucketObjectLockConfiguration. Así, terraform apply sigue creando todo sin pasos manuales.

locals {
  bucket_name = "${var.name}-indicators-${var.account_id}"
}

resource "aws_cloudformation_stack" "bucket" {
  name = "${var.name}-indicators-bucket"

  template_body = jsonencode({
    AWSTemplateFormatVersion = "2010-09-09"
    Description              = "Bucket de indicadores de AcademicTrack (gestionado por Terraform)"
    Resources = {
      Bucket = {
        Type           = "AWS::S3::Bucket"
        DeletionPolicy = "Delete"
        Properties = {
          BucketName = local.bucket_name
          BucketEncryption = {
            ServerSideEncryptionConfiguration = [{
              ServerSideEncryptionByDefault = { SSEAlgorithm = "AES256" }
            }]
          }
          PublicAccessBlockConfiguration = {
            BlockPublicAcls       = true
            BlockPublicPolicy     = true
            IgnorePublicAcls      = true
            RestrictPublicBuckets = true
          }
          LifecycleConfiguration = {
            Rules = [{
              Id               = "expirar-uploads"
              Status           = "Enabled"
              Prefix           = "uploads/"
              ExpirationInDays = var.uploads_expiration_days
            }]
          }
          Tags = [for k, v in var.tags : { Key = k, Value = v }]
        }
      }
    }
    Outputs = {
      BucketName = { Value = { Ref = "Bucket" } }
      BucketArn  = { Value = { "Fn::GetAtt" = ["Bucket", "Arn"] } }
    }
  })

  tags = var.tags
}

# Solo TLS: deniega cualquier solicitud que no use HTTPS
resource "aws_s3_bucket_policy" "tls_only" {
  bucket = aws_cloudformation_stack.bucket.outputs["BucketName"]
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "DenyInsecureTransport"
      Effect    = "Deny"
      Principal = "*"
      Action    = "s3:*"
      Resource = [
        aws_cloudformation_stack.bucket.outputs["BucketArn"],
        "${aws_cloudformation_stack.bucket.outputs["BucketArn"]}/*",
      ]
      Condition = { Bool = { "aws:SecureTransport" = "false" } }
    }]
  })
}

# ---------------------------------------------------------------- Lambda

resource "aws_cloudwatch_log_group" "this" {
  name              = "/aws/lambda/${var.name}-indicator-processor"
  retention_in_days = var.log_retention_days
  tags              = var.tags
}

resource "aws_lambda_function" "this" {
  function_name = "${var.name}-indicator-processor"
  description   = "Parsea los Excel de indicadores de uploads/ y escribe las métricas en processed/"
  role          = var.role_arn
  runtime       = "dotnet8"
  handler       = "AcademicTrack.Lambda.IndicatorProcessor::AcademicTrack.Lambda.IndicatorProcessor.Function::FunctionHandler"
  architectures = ["x86_64"]
  memory_size   = var.memory_size
  timeout       = var.timeout

  filename         = var.zip_path
  source_code_hash = filebase64sha256(var.zip_path)

  logging_config {
    log_format = "Text"
    log_group  = aws_cloudwatch_log_group.this.name
  }

  tags = var.tags
}

resource "aws_lambda_function_event_invoke_config" "this" {
  function_name                = aws_lambda_function.this.function_name
  maximum_retry_attempts       = 2
  maximum_event_age_in_seconds = 3600
}

resource "aws_lambda_permission" "allow_s3" {
  statement_id   = "AllowS3Invoke"
  action         = "lambda:InvokeFunction"
  function_name  = aws_lambda_function.this.function_name
  principal      = "s3.amazonaws.com"
  source_arn     = aws_cloudformation_stack.bucket.outputs["BucketArn"]
  source_account = var.account_id
}

resource "aws_s3_bucket_notification" "this" {
  bucket = aws_cloudformation_stack.bucket.outputs["BucketName"]

  lambda_function {
    lambda_function_arn = aws_lambda_function.this.arn
    events              = ["s3:ObjectCreated:*"]
    filter_prefix       = "uploads/" # nunca processed/: la Lambda no se dispara a sí misma
  }

  depends_on = [aws_lambda_permission.allow_s3]
}
