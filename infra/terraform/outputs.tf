output "app_url" {
  description = "URL de la aplicación (certificado autofirmado: aceptar la advertencia del navegador)."
  value       = "https://${module.alb.dns_name}"
}

output "swagger_url" {
  value = "https://${module.alb.dns_name}/swagger"
}

output "health_url" {
  value = "https://${module.alb.dns_name}/health"
}

output "vpc_id" {
  value = module.network.vpc_id
}

output "nat_public_ips" {
  value = module.network.nat_public_ips
}

output "ecr_repositories" {
  value = module.ecr.repository_urls
}

output "db_endpoint" {
  value = module.database.endpoint
}

output "admin_password_secret_arn" {
  description = "aws secretsmanager get-secret-value --secret-id <arn> para la contraseña inicial del admin."
  value       = module.database.admin_password_secret_arn
}

output "cluster_name" {
  value = aws_ecs_cluster.this.name
}

output "services" {
  value = {
    frontend = module.frontend.service_name
    backend  = module.backend.service_name
  }
}

output "indicators_bucket" {
  value = module.indicator_processor.bucket_name
}

output "indicator_processor_lambda" {
  value = module.indicator_processor.function_name
}

output "dashboard_url" {
  value = "https://${var.region}.console.aws.amazon.com/cloudwatch/home?region=${var.region}#dashboards/dashboard/${module.observability.dashboard_name}"
}

output "sns_topic_arn" {
  value = module.observability.sns_topic_arn
}
