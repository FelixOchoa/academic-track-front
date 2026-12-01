# AcademicTrack en AWS: módulo raíz. Conecta los módulos de cada capa.
#
#   Internet -> ALB (HTTPS, subredes públicas) -> ECS Fargate frontend / backend (subredes privadas, 2 zonas)
#            -> RDS PostgreSQL Multi-AZ (subredes de datos)       Excel: S3 -> Lambda -> S3
#
# Toda la infraestructura se crea con terraform apply; las imágenes y el ZIP de la Lambda los compila deploy.sh.

data "aws_caller_identity" "current" {}

# El Learner Lab no permite crear roles IAM: ECS (ejecución y tarea) y Lambda usan LabRole.
data "aws_iam_role" "lab" {
  name = var.lab_role_name
}

locals {
  account_id = data.aws_caller_identity.current.account_id
  role_arn   = data.aws_iam_role.lab.arn
}

module "network" {
  source = "./modules/network"

  name                = var.name
  region              = var.region
  cidr                = var.vpc_cidr
  azs                 = var.azs
  public_subnet_cidrs = var.public_subnet_cidrs
  app_subnet_cidrs    = var.app_subnet_cidrs
  data_subnet_cidrs   = var.data_subnet_cidrs
  nat_gateway_per_az  = var.nat_gateway_per_az
  tags                = { Capa = "red" }
}

module "security" {
  source = "./modules/security"

  name   = var.name
  vpc_id = module.network.vpc_id
  tags   = { Capa = "red" }
}

module "ecr" {
  source = "./modules/ecr"

  name         = var.name
  repositories = ["frontend", "backend"]
}

module "database" {
  source = "./modules/database"

  name                  = var.name
  subnet_ids            = module.network.data_subnet_ids
  security_group_ids    = [module.security.rds_sg_id]
  instance_class        = var.db_instance_class
  multi_az              = var.db_multi_az
  backup_retention_days = var.db_backup_retention_days
  tags                  = { Capa = "datos" }
}

module "alb" {
  source = "./modules/alb"

  name              = var.name
  vpc_id            = module.network.vpc_id
  public_subnet_ids = module.network.public_subnet_ids
  security_group_id = module.security.alb_sg_id
  tags              = { Capa = "red" }
}

module "indicator_processor" {
  source = "./modules/indicator-processor"

  name               = var.name
  account_id         = local.account_id
  role_arn           = local.role_arn
  zip_path           = var.lambda_zip_path
  log_retention_days = var.log_retention_days
  tags               = { Capa = "objetos" }
}

# ---------------------------------------------------------------- Cómputo

resource "aws_ecs_cluster" "this" {
  name = "${var.name}-cluster"

  setting {
    name  = "containerInsights"
    value = "enabled" # métricas de memoria, red y número de tareas
  }

  tags = { Capa = "computo" }
}

resource "aws_ecs_cluster_capacity_providers" "this" {
  cluster_name       = aws_ecs_cluster.this.name
  capacity_providers = ["FARGATE", "FARGATE_SPOT"]

  default_capacity_provider_strategy {
    capacity_provider = "FARGATE"
    weight            = 1
  }
}

module "backend" {
  source = "./modules/ecs-service"

  name           = "${var.name}-backend"
  region         = var.region
  cluster_id     = aws_ecs_cluster.this.id
  cluster_name   = aws_ecs_cluster.this.name
  image          = "${module.ecr.repository_urls["backend"]}:${var.image_tag}"
  container_name = "api"
  container_port = 80
  cpu            = var.backend.cpu
  memory         = var.backend.memory

  environment = {
    ASPNETCORE_ENVIRONMENT = "Production"
    ASPNETCORE_URLS        = "http://+:80"
    AWS_REGION             = var.region
    Indicators__BucketName = module.indicator_processor.bucket_name # activa el modo S3 + Lambda
  }
  secrets = {
    ConnectionStrings__DefaultConnection = module.database.db_connection_secret_arn
    Jwt__Key                             = module.database.jwt_key_secret_arn
    Seed__AdminPassword                  = module.database.admin_password_secret_arn
  }

  execution_role_arn = local.role_arn
  task_role_arn      = local.role_arn
  subnet_ids         = module.network.app_subnet_ids
  security_group_ids = [module.security.backend_sg_id]

  target_group_arn        = module.alb.backend_target_group_arn
  target_group_arn_suffix = module.alb.backend_target_group_arn_suffix
  alb_arn_suffix          = module.alb.arn_suffix

  min_count                  = var.backend.min_count
  max_count                  = var.backend.max_count
  cpu_target                 = var.backend.cpu_target
  requests_per_target        = var.backend.requests_per_target
  health_check_grace_seconds = 120 # migraciones y sembrado al arrancar
  log_retention_days         = var.log_retention_days
  tags                       = { Capa = "backend" }

  depends_on = [module.database, aws_ecs_cluster_capacity_providers.this]
}

module "frontend" {
  source = "./modules/ecs-service"

  name           = "${var.name}-frontend"
  region         = var.region
  cluster_id     = aws_ecs_cluster.this.id
  cluster_name   = aws_ecs_cluster.this.name
  image          = "${module.ecr.repository_urls["frontend"]}:${var.image_tag}"
  container_name = "web"
  container_port = 3000
  cpu            = var.frontend.cpu
  memory         = var.frontend.memory

  execution_role_arn = local.role_arn
  task_role_arn      = local.role_arn
  subnet_ids         = module.network.app_subnet_ids
  security_group_ids = [module.security.frontend_sg_id]

  target_group_arn        = module.alb.frontend_target_group_arn
  target_group_arn_suffix = module.alb.frontend_target_group_arn_suffix
  alb_arn_suffix          = module.alb.arn_suffix

  min_count           = var.frontend.min_count
  max_count           = var.frontend.max_count
  cpu_target          = var.frontend.cpu_target
  requests_per_target = var.frontend.requests_per_target
  log_retention_days  = var.log_retention_days
  tags                = { Capa = "frontend" }

  depends_on = [aws_ecs_cluster_capacity_providers.this]
}

# ---------------------------------------------------------------- Observabilidad y costos

module "observability" {
  source = "./modules/observability"

  name                   = var.name
  region                 = var.region
  alarm_email            = var.alarm_email
  alb_arn_suffix         = module.alb.arn_suffix
  frontend_tg_arn_suffix = module.alb.frontend_target_group_arn_suffix
  backend_tg_arn_suffix  = module.alb.backend_target_group_arn_suffix
  cluster_name           = aws_ecs_cluster.this.name
  frontend_service_name  = module.frontend.service_name
  backend_service_name   = module.backend.service_name
  db_identifier          = module.database.identifier
  lambda_function_name   = module.indicator_processor.function_name
  cpu_target             = var.backend.cpu_target
  enable_budget          = var.enable_budget
  monthly_budget_usd     = var.monthly_budget_usd
  tags                   = { Capa = "observabilidad" }
}
