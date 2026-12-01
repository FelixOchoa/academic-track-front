output "endpoint" {
  value = aws_db_instance.this.address
}

output "identifier" {
  value = aws_db_instance.this.identifier
}

output "db_connection_secret_arn" {
  value = aws_secretsmanager_secret.db_connection.arn
}

output "jwt_key_secret_arn" {
  value = aws_secretsmanager_secret.jwt_key.arn
}

output "admin_password_secret_arn" {
  value = aws_secretsmanager_secret.admin_password.arn
}

# Los secretos deben tener versión antes de que una tarea los lea
output "secret_versions_ready" {
  value = [
    aws_secretsmanager_secret_version.db_connection.id,
    aws_secretsmanager_secret_version.jwt_key.id,
    aws_secretsmanager_secret_version.admin_password.id,
  ]
}
