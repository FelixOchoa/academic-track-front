# PostgreSQL 16 en RDS Multi-AZ: principal en una zona y réplica síncrona en espera en otra.
# La conmutación es automática y el punto de conexión (DNS) no cambia.
# También guarda en Secrets Manager todos los secretos que necesita la API.

resource "random_password" "db" {
  length  = 32
  special = false # va dentro de la cadena de conexión
}

resource "random_password" "jwt" {
  length  = 96
  special = false
}

resource "random_password" "admin" {
  length           = 20
  special          = true
  override_special = "*!#%"
  min_upper        = 2
  min_lower        = 2
  min_numeric      = 2
  min_special      = 1
}

resource "aws_db_subnet_group" "this" {
  name        = "${var.name}-db-subnets"
  description = "Subredes privadas de datos de ${var.name}"
  subnet_ids  = var.subnet_ids
  tags        = var.tags
}

resource "aws_db_instance" "this" {
  identifier     = "${var.name}-db"
  engine         = "postgres"
  engine_version = var.engine_version
  instance_class = var.instance_class

  allocated_storage     = 20
  max_allocated_storage = var.max_allocated_storage # autoescalado de almacenamiento con techo de gasto
  storage_type          = "gp3"
  storage_encrypted     = true # cifrado en reposo con aws/rds

  db_name  = var.db_name
  username = var.username
  password = random_password.db.result

  db_subnet_group_name   = aws_db_subnet_group.this.name
  vpc_security_group_ids = var.security_group_ids
  publicly_accessible    = false

  multi_az                        = var.multi_az
  backup_retention_period         = var.backup_retention_days
  backup_window                   = "08:00-08:30" # 03:00 hora de Colombia
  maintenance_window              = "sun:09:00-sun:09:30"
  copy_tags_to_snapshot           = true
  auto_minor_version_upgrade      = true
  enabled_cloudwatch_logs_exports = ["postgresql"]

  # Laboratorio: se puede destruir completo. En producción: deletion_protection = true y snapshot final.
  deletion_protection = var.deletion_protection
  skip_final_snapshot = !var.deletion_protection
  apply_immediately   = true

  tags = merge(var.tags, { Name = "${var.name}-db" })
}

# ---------------------------------------------------------------- Secrets Manager
# ECS los inyecta como variables de entorno; nunca aparecen en el código, la imagen ni la task definition.

resource "aws_secretsmanager_secret" "db_connection" {
  name                    = "${var.name}/db-connection"
  description             = "Cadena de conexión de la API a RDS (ConnectionStrings__DefaultConnection)"
  recovery_window_in_days = 0
  tags                    = var.tags
}

resource "aws_secretsmanager_secret_version" "db_connection" {
  secret_id = aws_secretsmanager_secret.db_connection.id
  secret_string = join(";", [
    "Host=${aws_db_instance.this.address}",
    "Port=5432",
    "Database=${var.db_name}",
    "Username=${var.username}",
    "Password=${random_password.db.result}",
    "SSL Mode=Require",     # TLS obligatorio (RDS PostgreSQL 16 tiene rds.force_ssl=1)
    "Maximum Pool Size=40", # techo de conexiones por tarea
    "Keepalive=30",         # detecta pronto conexiones rotas tras una conmutación Multi-AZ
    "Timeout=15",
  ])
}

resource "aws_secretsmanager_secret" "jwt_key" {
  name                    = "${var.name}/jwt-key"
  description             = "Clave de firma de los JWT (Jwt__Key)"
  recovery_window_in_days = 0
  tags                    = var.tags
}

resource "aws_secretsmanager_secret_version" "jwt_key" {
  secret_id     = aws_secretsmanager_secret.jwt_key.id
  secret_string = random_password.jwt.result
}

resource "aws_secretsmanager_secret" "admin_password" {
  name                    = "${var.name}/admin-password"
  description             = "Contraseña inicial del usuario admin (Seed__AdminPassword)"
  recovery_window_in_days = 0
  tags                    = var.tags
}

resource "aws_secretsmanager_secret_version" "admin_password" {
  secret_id     = aws_secretsmanager_secret.admin_password.id
  secret_string = random_password.admin.result
}
