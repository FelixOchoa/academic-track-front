# Un único ALB público en las subredes públicas de todas las zonas.
#   HTTP 80  -> redirección 301 a HTTPS
#   HTTPS 443 -> "/" al frontend; "/api/*", "/swagger*" y "/health*" al backend (mismo dominio, sin CORS)
# El laboratorio no tiene dominio propio: Terraform genera un certificado autofirmado para el DNS del ALB
# y lo importa en ACM. Con un dominio, se reemplaza por un certificado público de ACM validado por DNS.

resource "aws_lb" "this" {
  name                       = "${var.name}-alb"
  load_balancer_type         = "application"
  internal                   = false
  subnets                    = var.public_subnet_ids
  security_groups            = [var.security_group_id]
  drop_invalid_header_fields = true

  tags = var.tags
}

resource "aws_lb_target_group" "frontend" {
  name                 = "${var.name}-tg-front"
  port                 = 3000
  protocol             = "HTTP"
  target_type          = "ip"
  vpc_id               = var.vpc_id
  deregistration_delay = 30

  health_check {
    path                = "/login" # 200 si el servidor Next.js atiende ("/" redirige a /login)
    matcher             = "200"
    interval            = 10
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 2
  }

  tags = merge(var.tags, { Capa = "frontend" })
}

resource "aws_lb_target_group" "backend" {
  name                 = "${var.name}-tg-back"
  port                 = 80
  protocol             = "HTTP"
  target_type          = "ip"
  vpc_id               = var.vpc_id
  deregistration_delay = 30

  health_check {
    # Solo el proceso: una tarea sana pero saturada no se retira por la latencia de la base
    path                = "/health/live"
    matcher             = "200"
    interval            = 10
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 2
  }

  tags = merge(var.tags, { Capa = "backend" })
}

# ---------------------------------------------------------------- Certificado

resource "tls_private_key" "alb" {
  algorithm = "RSA"
  rsa_bits  = 2048
}

resource "tls_self_signed_cert" "alb" {
  private_key_pem       = tls_private_key.alb.private_key_pem
  validity_period_hours = var.certificate_validity_hours
  early_renewal_hours   = 72
  dns_names             = [aws_lb.this.dns_name]
  allowed_uses          = ["key_encipherment", "digital_signature", "server_auth"]

  subject {
    common_name  = aws_lb.this.dns_name
    organization = "AcademicTrack - Universidad Popular del Cesar"
  }
}

resource "aws_acm_certificate" "alb" {
  private_key      = tls_private_key.alb.private_key_pem
  certificate_body = tls_self_signed_cert.alb.cert_pem
  tags             = var.tags

  lifecycle {
    create_before_destroy = true
  }
}

# ---------------------------------------------------------------- Escuchas

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.this.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type = "redirect"
    redirect {
      port        = "443"
      protocol    = "HTTPS"
      status_code = "HTTP_301"
    }
  }
}

resource "aws_lb_listener" "https" {
  load_balancer_arn = aws_lb.this.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06" # TLS 1.3 y 1.2; rechaza 1.1
  certificate_arn   = aws_acm_certificate.alb.arn

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.frontend.arn
  }
}

resource "aws_lb_listener_rule" "backend" {
  listener_arn = aws_lb_listener.https.arn
  priority     = 10

  condition {
    path_pattern {
      values = ["/api/*", "/swagger*", "/health*"]
    }
  }
  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.backend.arn
  }
}
