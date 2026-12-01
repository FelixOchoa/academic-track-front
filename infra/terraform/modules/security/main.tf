# Grupos de seguridad encadenados por referencia (no por CIDR):
#   Internet -> sg-alb (80, 443) -> sg-frontend (3000) / sg-backend (80) -> sg-rds (5432)
# Ninguna regla abre el puerto 22. Las salidas también se restringen a lo necesario.

resource "aws_security_group" "alb" {
  name        = "${var.name}-alb"
  description = "ALB publico: HTTP 80 (redirige) y HTTPS 443 desde Internet"
  vpc_id      = var.vpc_id
  tags        = merge(var.tags, { Name = "sg-alb" })
}

resource "aws_security_group" "frontend" {
  name        = "${var.name}-frontend"
  description = "Tareas Next.js: 3000 solo desde el ALB"
  vpc_id      = var.vpc_id
  tags        = merge(var.tags, { Name = "sg-frontend" })
}

resource "aws_security_group" "backend" {
  name        = "${var.name}-backend"
  description = "Tareas de la API .NET: 80 solo desde el ALB"
  vpc_id      = var.vpc_id
  tags        = merge(var.tags, { Name = "sg-backend" })
}

resource "aws_security_group" "rds" {
  name        = "${var.name}-rds"
  description = "RDS PostgreSQL: 5432 solo desde el backend"
  vpc_id      = var.vpc_id
  tags        = merge(var.tags, { Name = "sg-rds" })
}

# ---------------------------------------------------------------- ALB
resource "aws_vpc_security_group_ingress_rule" "alb_http" {
  security_group_id = aws_security_group.alb.id
  description       = "HTTP desde Internet (solo redirige a HTTPS)"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_ingress_rule" "alb_https" {
  security_group_id = aws_security_group.alb.id
  description       = "HTTPS desde Internet"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_egress_rule" "alb_to_frontend" {
  security_group_id            = aws_security_group.alb.id
  description                  = "Reenvio y health check al frontend"
  ip_protocol                  = "tcp"
  from_port                    = 3000
  to_port                      = 3000
  referenced_security_group_id = aws_security_group.frontend.id
}

resource "aws_vpc_security_group_egress_rule" "alb_to_backend" {
  security_group_id            = aws_security_group.alb.id
  description                  = "Reenvio y health check al backend"
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
  referenced_security_group_id = aws_security_group.backend.id
}

# ---------------------------------------------------------------- Frontend
resource "aws_vpc_security_group_ingress_rule" "frontend_from_alb" {
  security_group_id            = aws_security_group.frontend.id
  description                  = "Unico origen: el ALB"
  ip_protocol                  = "tcp"
  from_port                    = 3000
  to_port                      = 3000
  referenced_security_group_id = aws_security_group.alb.id
}

resource "aws_vpc_security_group_egress_rule" "frontend_https" {
  security_group_id = aws_security_group.frontend.id
  description       = "ECR, CloudWatch Logs y Secrets Manager por el NAT"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = "0.0.0.0/0"
}

# ---------------------------------------------------------------- Backend
resource "aws_vpc_security_group_ingress_rule" "backend_from_alb" {
  security_group_id            = aws_security_group.backend.id
  description                  = "Unico origen: el ALB"
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
  referenced_security_group_id = aws_security_group.alb.id
}

resource "aws_vpc_security_group_egress_rule" "backend_to_rds" {
  security_group_id            = aws_security_group.backend.id
  description                  = "PostgreSQL"
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
  referenced_security_group_id = aws_security_group.rds.id
}

resource "aws_vpc_security_group_egress_rule" "backend_https" {
  security_group_id = aws_security_group.backend.id
  description       = "ECR, Secrets Manager, CloudWatch Logs y S3"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = "0.0.0.0/0"
}

# ---------------------------------------------------------------- RDS
resource "aws_vpc_security_group_ingress_rule" "rds_from_backend" {
  security_group_id            = aws_security_group.rds.id
  description                  = "Unica fuente de conexiones a la base"
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
  referenced_security_group_id = aws_security_group.backend.id
}
