output "bucket_name" {
  value = aws_cloudformation_stack.bucket.outputs["BucketName"]
}

output "bucket_arn" {
  value = aws_cloudformation_stack.bucket.outputs["BucketArn"]
}

output "function_name" {
  value = aws_lambda_function.this.function_name
}
