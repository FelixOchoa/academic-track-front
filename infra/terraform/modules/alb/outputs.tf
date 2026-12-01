output "dns_name" {
  value = aws_lb.this.dns_name
}

output "arn_suffix" {
  description = "Para las métricas de CloudWatch (dimensión LoadBalancer)."
  value       = aws_lb.this.arn_suffix
}

output "frontend_target_group_arn" {
  value = aws_lb_target_group.frontend.arn
}

output "backend_target_group_arn" {
  value = aws_lb_target_group.backend.arn
}

output "frontend_target_group_arn_suffix" {
  value = aws_lb_target_group.frontend.arn_suffix
}

output "backend_target_group_arn_suffix" {
  value = aws_lb_target_group.backend.arn_suffix
}

output "https_listener_arn" {
  value = aws_lb_listener.https.arn
}
