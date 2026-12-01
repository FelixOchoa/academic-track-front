# Red de tres capas en N zonas: subredes públicas (ALB y NAT), privadas de aplicación (tareas ECS)
# y privadas de datos (RDS, sin ruta a internet). Un NAT Gateway por zona para que la caída de una
# zona no deje a la otra sin salida (decisión de la sección 3.4 de la segunda entrega).

locals {
  az_count  = length(var.azs)
  nat_count = var.nat_gateway_per_az ? local.az_count : 1
}

resource "aws_vpc" "this" {
  cidr_block           = var.cidr
  enable_dns_support   = true
  enable_dns_hostnames = true # necesario para resolver el endpoint de RDS

  tags = merge(var.tags, { Name = "${var.name}-vpc" })
}

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id
  tags   = merge(var.tags, { Name = "${var.name}-igw" })
}

# ---------------------------------------------------------------- Subredes

resource "aws_subnet" "public" {
  count                   = local.az_count
  vpc_id                  = aws_vpc.this.id
  availability_zone       = var.azs[count.index]
  cidr_block              = var.public_subnet_cidrs[count.index]
  map_public_ip_on_launch = false # solo el ALB y los NAT viven aquí, y no lo necesitan

  tags = merge(var.tags, { Name = "${var.name}-pub-${substr(var.azs[count.index], -1, 1)}", Nivel = "publica" })
}

resource "aws_subnet" "app" {
  count             = local.az_count
  vpc_id            = aws_vpc.this.id
  availability_zone = var.azs[count.index]
  cidr_block        = var.app_subnet_cidrs[count.index]

  tags = merge(var.tags, { Name = "${var.name}-app-${substr(var.azs[count.index], -1, 1)}", Nivel = "privada-aplicacion" })
}

resource "aws_subnet" "data" {
  count             = local.az_count
  vpc_id            = aws_vpc.this.id
  availability_zone = var.azs[count.index]
  cidr_block        = var.data_subnet_cidrs[count.index]

  tags = merge(var.tags, { Name = "${var.name}-data-${substr(var.azs[count.index], -1, 1)}", Nivel = "privada-datos" })
}

# ---------------------------------------------------------------- NAT

resource "aws_eip" "nat" {
  count  = local.nat_count
  domain = "vpc"
  tags   = merge(var.tags, { Name = "${var.name}-nat-${count.index}" })
}

resource "aws_nat_gateway" "this" {
  count         = local.nat_count
  allocation_id = aws_eip.nat[count.index].id
  subnet_id     = aws_subnet.public[count.index].id
  tags          = merge(var.tags, { Name = "${var.name}-nat-${substr(var.azs[count.index], -1, 1)}" })

  depends_on = [aws_internet_gateway.this]
}

# ---------------------------------------------------------------- Tablas de rutas

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.this.id
  }
  tags = merge(var.tags, { Name = "${var.name}-rt-public" })
}

resource "aws_route_table_association" "public" {
  count          = local.az_count
  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

# Una tabla privada por zona: cada zona sale por su propio NAT
resource "aws_route_table" "app" {
  count  = local.az_count
  vpc_id = aws_vpc.this.id
  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.this[var.nat_gateway_per_az ? count.index : 0].id
  }
  tags = merge(var.tags, { Name = "${var.name}-rt-app-${substr(var.azs[count.index], -1, 1)}" })
}

resource "aws_route_table_association" "app" {
  count          = local.az_count
  subnet_id      = aws_subnet.app[count.index].id
  route_table_id = aws_route_table.app[count.index].id
}

# Datos: sin ninguna ruta a internet (solo la local de la VPC)
resource "aws_route_table" "data" {
  vpc_id = aws_vpc.this.id
  tags   = merge(var.tags, { Name = "${var.name}-rt-data" })
}

resource "aws_route_table_association" "data" {
  count          = local.az_count
  subnet_id      = aws_subnet.data[count.index].id
  route_table_id = aws_route_table.data.id
}

# Endpoint gateway de S3: gratuito; las capas de imágenes de ECR y el bucket de indicadores no pasan por el NAT
resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.this.id
  service_name      = "com.amazonaws.${var.region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = aws_route_table.app[*].id
  tags              = merge(var.tags, { Name = "${var.name}-vpce-s3" })
}
