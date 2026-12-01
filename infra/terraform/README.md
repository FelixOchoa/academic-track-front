# Infraestructura de AcademicTrack (Terraform)

Toda la infraestructura de AcademicTrack en AWS está en esta carpeta. `terraform apply` crea la solución completa desde cero. Solo las imágenes de contenedor y el ZIP de la Lambda se compilan aparte, con `deploy.sh`.

```
Internet ──HTTPS──> ALB (subredes públicas, 2 AZ)
                     │ /                    │ /api/* · /swagger* · /health*
                     ▼                      ▼
          ECS Fargate frontend      ECS Fargate backend        (subredes privadas de aplicación,
          Next.js :3000, 2–4 tareas .NET 8 :80, 2–4 tareas      salida por un NAT por zona)
                                            │ 5432 (TLS)            │ S3 (endpoint gateway)
                                            ▼                       ▼
                         RDS PostgreSQL 16 Multi-AZ        s3://acadtrack-indicators-<cuenta>
                         (subredes privadas de datos,       uploads/ ──evento──> Lambda .NET 8
                          sin ruta a internet)              processed/ <──JSON──┘
```

## Módulos

| Módulo | Qué crea | Capa |
| --- | --- | --- |
| `modules/network` | VPC `10.0.0.0/16`; subredes públicas, privadas de aplicación y privadas de datos en cada zona; IGW; un NAT por zona; tablas de rutas; endpoint gateway de S3 | red |
| `modules/security` | Grupos de seguridad encadenados por referencia: `sg-alb` → `sg-frontend` (3000) / `sg-backend` (80) → `sg-rds` (5432); sin puerto 22 | red |
| `modules/ecr` | Repositorios `frontend` y `backend` con tags inmutables, escaneo al subir y retención de 10 imágenes | — |
| `modules/database` | RDS PostgreSQL 16 Multi-AZ, cifrada, gp3 con autoescalado a 50 GiB y 7 días de backups; secretos de conexión, JWT y admin en Secrets Manager | datos |
| `modules/alb` | ALB con HTTPS (TLS 1.3/1.2), redirección 80→443, reglas por ruta y health checks | red |
| `modules/ecs-service` | **Reutilizable**: task definition, servicio Fargate en subredes privadas, circuit breaker con rollback y autoescalado por CPU y por solicitudes por tarea. Se usa para el frontend y para el backend | frontend / backend |
| `modules/indicator-processor` | Bucket de indicadores (cifrado, sin acceso público, solo TLS), Lambda .NET 8 y notificación de S3 | objetos |
| `modules/observability` | Tema SNS con correo, 10 alarmas, tablero de CloudWatch y presupuesto mensual en AWS Budgets | observabilidad |

Todos los recursos llevan las etiquetas `Proyecto`, `Capa`, `Ambiente`, `Responsable` y `Expiracion`.

## Variables principales

| Variable | Por defecto | Uso |
| --- | --- | --- |
| `region` | `us-east-1` | Región |
| `azs` | `["us-east-1a","us-east-1b"]` | Zonas (mínimo 2, validado) |
| `vpc_cidr`, `*_subnet_cidrs` | `10.0.0.0/16`, `/24` por subred | Direccionamiento |
| `nat_gateway_per_az` | `true` | `false` usa un solo NAT (ahorro, pero punto único de falla) |
| `frontend`, `backend` | 0,25/0,5 vCPU; 2–4 tareas; CPU objetivo 50 % | Tamaño y escalado de cada servicio |
| `db_instance_class`, `db_multi_az` | `db.t3.micro`, `true` | Base de datos |
| `image_tag` | `1.0` | Versión de las imágenes; cambiarla hace un rolling update |
| `alarm_email` | — | Correo para alarmas y presupuesto |
| `enable_budget`, `monthly_budget_usd` | `true`, `100` | Presupuesto en AWS Budgets |

Para cambiar valores, copia `terraform.tfvars.example` a `terraform.tfvars`.

## Desplegar

En AWS CloudShell del Learner Lab (us-east-1), desde la raíz del repositorio del frontend:

```bash
ALARM_EMAIL=correo@dominio BACKEND_REF=main bash infra/terraform/deploy.sh
```

El script:
1. Instala Terraform y .NET 8 si faltan.
2. Crea el bucket del estado remoto (`acadtrack-tfstate-<cuenta>`, con versionado y bloqueo `use_lockfile`).
3. Compila la Lambda, el backend y el frontend.
4. Crea los repositorios de ECR, sube las imágenes y ejecuta `terraform apply`.

La primera vez tarda entre 20 y 30 minutos, sobre todo por RDS Multi-AZ. Al terminar, muestra la URL, Swagger, el tablero y cómo leer la contraseña inicial del admin:

```bash
aws secretsmanager get-secret-value --secret-id acadtrack/admin-password --query SecretString --output text
```

Nueva versión sin caída: `TAG=1.1 bash infra/terraform/deploy.sh`.

## Destruir

```bash
bash infra/terraform/destroy.sh
```

El script vacía el bucket de indicadores y ejecuta `terraform destroy`. El bucket del estado se conserva.

## Adaptaciones al Learner Lab

- **Roles IAM:** no se pueden crear. ECS y Lambda usan `LabRole` (`data "aws_iam_role"`). El mínimo privilegio se compensa con la red (subredes privadas y grupos de seguridad por referencia) y con políticas de recurso, como la del bucket, que solo acepta TLS.
- **Bucket de indicadores:** el rol `voclabs` tiene denegado `s3:GetBucketObjectLockConfiguration`, que el recurso `aws_s3_bucket` lee siempre. Por eso el bucket se crea con un stack de CloudFormation gestionado por Terraform y sigue dentro de `terraform apply`.
- **Certificado:** no hay dominio propio, así que Terraform genera un certificado autofirmado para el DNS del ALB y lo importa en ACM. El tráfico va cifrado, pero el navegador muestra una advertencia. Con un dominio se usaría un certificado público de ACM.
