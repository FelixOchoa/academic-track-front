# Despliegue de AcademicTrack en AWS

AcademicTrack corre en AWS (Learner Lab de AWS Academy, us-east-1) con alta disponibilidad en dos zonas:

- un ALB con HTTPS;
- frontend Next.js y API .NET 8 en **ECS Fargate**, en subredes privadas;
- **RDS PostgreSQL Multi-AZ**;
- procesamiento de los Excel de indicadores con **S3 + Lambda**.

Toda la infraestructura está en Terraform. Los módulos, las variables y el procedimiento completo están en [`infra/terraform/README.md`](infra/terraform/README.md).

![Vista de despliegue de AcademicTrack en AWS](docs/vista-despliegue.png)

![Vista de componentes y conectores](docs/vista-componentes.png)

Diagramas editables en [`docs/vista-despliegue.drawio`](docs/vista-despliegue.drawio) y [`docs/vista-componentes.drawio`](docs/vista-componentes.drawio) (se abren en [app.diagrams.net](https://app.diagrams.net) o con la extensión Draw.io de VS Code).

## Desplegar

En AWS CloudShell, desde la raíz de este repositorio:

```bash
ALARM_EMAIL=correo@dominio BACKEND_REF=main bash infra/terraform/deploy.sh
```

Tarda entre 20 y 30 minutos. Al terminar muestra:

- la URL HTTPS de la aplicación (el certificado es autofirmado: hay que aceptar la advertencia del navegador);
- Swagger;
- el tablero de CloudWatch;
- el comando para leer la contraseña inicial del administrador en Secrets Manager.

AWS envía un correo para confirmar la suscripción a las alarmas: hay que aceptarlo.

## Borrar todo

```bash
bash infra/terraform/destroy.sh
```

## Resumen de la arquitectura

| Capa | Recursos |
| --- | --- |
| Red | VPC `10.0.0.0/16`: subredes públicas (ALB y NAT), privadas de aplicación (tareas) y privadas de datos (RDS, sin ruta a internet) en us-east-1a y us-east-1b. Un NAT Gateway por zona y endpoint gateway de S3 |
| Seguridad | Grupos de seguridad encadenados por referencia (`sg-alb` → `sg-frontend`/`sg-backend` → `sg-rds`), sin puerto 22. TLS 1.3/1.2 en el ALB. RDS, S3, ECR y secretos cifrados. Secretos generados por Terraform en Secrets Manager |
| Cómputo | ECS Fargate: frontend (0,25 vCPU, 0,5 GB) y backend (0,5 vCPU, 1 GB). Cada uno con 2 a 4 tareas y autoescalado por CPU (50 %) y por solicitudes por tarea |
| Datos | RDS PostgreSQL 16 Multi-AZ, `db.t3.micro`, gp3 con autoescalado hasta 50 GB, backups de 7 días |
| Excel | S3 (`uploads/` → evento) → Lambda .NET 8 → `processed/{programa}/{sección}.json` → panel |
| Operación | Tablero de CloudWatch, 10 alarmas con aviso por SNS, AWS Budgets y logs de 14 días |

## Adaptaciones al Learner Lab

- **Roles IAM:** no se pueden crear, así que ECS y Lambda usan `LabRole`.
- **Bucket de indicadores:** el lab no deja leer la configuración de Object Lock de un bucket, que el recurso `aws_s3_bucket` de Terraform consulta siempre. Por eso el bucket se crea con un stack de CloudFormation gestionado por Terraform.
- **Certificado:** no hay dominio propio, así que el certificado es autofirmado (generado por Terraform e importado en ACM).
