# Observabilidad y control de gasto: tema SNS con correo, alarmas sobre las métricas clave,
# un tablero de CloudWatch con todas las capas y un presupuesto mensual en AWS Budgets.

resource "aws_sns_topic" "alerts" {
  name = "${var.name}-alertas"
  tags = var.tags
}

resource "aws_sns_topic_subscription" "email" {
  count     = var.alarm_email == "" ? 0 : 1
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alarm_email # AWS envía un correo de confirmación que hay que aceptar
}

locals {
  actions = [aws_sns_topic.alerts.arn]

  # Alarmas declarativas: nombre => definición (todas notifican al entrar en ALARM y al volver a OK)
  alarms = {
    "alb-5xx" = {
      description = "El ALB devolvió errores 5xx (sin destinos sanos o tiempos agotados)"
      namespace   = "AWS/ApplicationELB"
      metric      = "HTTPCode_ELB_5XX_Count"
      dimensions  = { LoadBalancer = var.alb_arn_suffix }
      statistic   = "Sum"
      extended    = null
      period      = 60
      evaluation  = 3
      threshold   = 5
      comparison  = "GreaterThanThreshold"
    }
    "backend-5xx" = {
      description = "La API devolvió errores 5xx"
      namespace   = "AWS/ApplicationELB"
      metric      = "HTTPCode_Target_5XX_Count"
      dimensions  = { LoadBalancer = var.alb_arn_suffix, TargetGroup = var.backend_tg_arn_suffix }
      statistic   = "Sum"
      extended    = null
      period      = 60
      evaluation  = 3
      threshold   = 10
      comparison  = "GreaterThanThreshold"
    }
    "frontend-destinos-mal-estado" = {
      description = "Una tarea del frontend no pasa el health check"
      namespace   = "AWS/ApplicationELB"
      metric      = "UnHealthyHostCount"
      dimensions  = { LoadBalancer = var.alb_arn_suffix, TargetGroup = var.frontend_tg_arn_suffix }
      statistic   = "Maximum"
      extended    = null
      period      = 60
      evaluation  = 2
      threshold   = 0
      comparison  = "GreaterThanThreshold"
    }
    "backend-destinos-mal-estado" = {
      description = "Una tarea del backend no pasa el health check"
      namespace   = "AWS/ApplicationELB"
      metric      = "UnHealthyHostCount"
      dimensions  = { LoadBalancer = var.alb_arn_suffix, TargetGroup = var.backend_tg_arn_suffix }
      statistic   = "Maximum"
      extended    = null
      period      = 60
      evaluation  = 2
      threshold   = 0
      comparison  = "GreaterThanThreshold"
    }
    "latencia-p95" = {
      description = "Latencia p95 de las respuestas mayor a 1 s"
      namespace   = "AWS/ApplicationELB"
      metric      = "TargetResponseTime"
      dimensions  = { LoadBalancer = var.alb_arn_suffix }
      statistic   = null
      extended    = "p95"
      period      = 60
      evaluation  = 5
      threshold   = 1
      comparison  = "GreaterThanThreshold"
    }
    "backend-cpu-alta" = {
      description = "CPU promedio del backend sobre 80 % (el autoescalado debería estar actuando)"
      namespace   = "AWS/ECS"
      metric      = "CPUUtilization"
      dimensions  = { ClusterName = var.cluster_name, ServiceName = var.backend_service_name }
      statistic   = "Average"
      extended    = null
      period      = 60
      evaluation  = 5
      threshold   = 80
      comparison  = "GreaterThanThreshold"
    }
    "rds-cpu-alta" = {
      description = "CPU de RDS sobre 70 % durante 10 minutos"
      namespace   = "AWS/RDS"
      metric      = "CPUUtilization"
      dimensions  = { DBInstanceIdentifier = var.db_identifier }
      statistic   = "Average"
      extended    = null
      period      = 60
      evaluation  = 10
      threshold   = 70
      comparison  = "GreaterThanThreshold"
    }
    "rds-conexiones" = {
      description = "Conexiones a RDS por encima del 70 % del pool (4 tareas x 40)"
      namespace   = "AWS/RDS"
      metric      = "DatabaseConnections"
      dimensions  = { DBInstanceIdentifier = var.db_identifier }
      statistic   = "Maximum"
      extended    = null
      period      = 60
      evaluation  = 5
      threshold   = 110
      comparison  = "GreaterThanThreshold"
    }
    "rds-almacenamiento" = {
      description = "Menos de 4 GiB libres en RDS"
      namespace   = "AWS/RDS"
      metric      = "FreeStorageSpace"
      dimensions  = { DBInstanceIdentifier = var.db_identifier }
      statistic   = "Minimum"
      extended    = null
      period      = 300
      evaluation  = 1
      threshold   = 4294967296
      comparison  = "LessThanThreshold"
    }
    "lambda-errores" = {
      description = "La Lambda de procesamiento de Excel falló"
      namespace   = "AWS/Lambda"
      metric      = "Errors"
      dimensions  = { FunctionName = var.lambda_function_name }
      statistic   = "Sum"
      extended    = null
      period      = 300
      evaluation  = 1
      threshold   = 0
      comparison  = "GreaterThanThreshold"
    }
  }
}

resource "aws_cloudwatch_metric_alarm" "this" {
  for_each = local.alarms

  alarm_name          = "${var.name}-${each.key}"
  alarm_description   = each.value.description
  namespace           = each.value.namespace
  metric_name         = each.value.metric
  dimensions          = each.value.dimensions
  statistic           = each.value.extended == null ? each.value.statistic : null
  extended_statistic  = each.value.extended
  period              = each.value.period
  evaluation_periods  = each.value.evaluation
  threshold           = each.value.threshold
  comparison_operator = each.value.comparison
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.actions
  ok_actions          = local.actions
  tags                = var.tags
}

# ---------------------------------------------------------------- Tablero

locals {
  alb   = ["AWS/ApplicationELB"]
  front = var.frontend_service_name
  back  = var.backend_service_name
}

resource "aws_cloudwatch_dashboard" "this" {
  dashboard_name = "${var.name}-operacion"
  dashboard_body = jsonencode({
    widgets = [
      {
        type       = "text", x = 0, y = 0, width = 24, height = 2
        properties = { markdown = "## AcademicTrack · Operación en AWS\nALB → ECS Fargate (frontend y backend, 2 zonas) → RDS PostgreSQL Multi-AZ · Excel: S3 → Lambda. Alarmas en el tema SNS **${aws_sns_topic.alerts.name}**." }
      },
      {
        type = "metric", x = 0, y = 2, width = 8, height = 6
        properties = {
          title = "Solicitudes y errores del ALB", region = var.region, stat = "Sum", period = 60, view = "timeSeries"
          metrics = [
            ["AWS/ApplicationELB", "RequestCount", "LoadBalancer", var.alb_arn_suffix, { label = "Solicitudes" }],
            [".", "HTTPCode_Target_5XX_Count", ".", ".", { label = "5xx de las tareas" }],
            [".", "HTTPCode_ELB_5XX_Count", ".", ".", { label = "5xx del ALB" }],
          ]
        }
      },
      {
        type = "metric", x = 8, y = 2, width = 8, height = 6
        properties = {
          title = "Latencia de respuesta (s)", region = var.region, period = 60, view = "timeSeries"
          metrics = [
            ["AWS/ApplicationELB", "TargetResponseTime", "LoadBalancer", var.alb_arn_suffix, { stat = "p50", label = "p50" }],
            ["...", { stat = "p95", label = "p95" }],
          ]
        }
      },
      {
        type = "metric", x = 16, y = 2, width = 8, height = 6
        properties = {
          title = "Destinos sanos por servicio", region = var.region, stat = "Minimum", period = 60, view = "timeSeries"
          metrics = [
            ["AWS/ApplicationELB", "HealthyHostCount", "TargetGroup", var.frontend_tg_arn_suffix, "LoadBalancer", var.alb_arn_suffix, { label = "frontend" }],
            ["...", var.backend_tg_arn_suffix, ".", ".", { label = "backend" }],
          ]
        }
      },
      {
        type = "metric", x = 0, y = 8, width = 8, height = 6
        properties = {
          title = "CPU de los servicios ECS (%)", region = var.region, stat = "Average", period = 60, view = "timeSeries"
          metrics = [
            ["AWS/ECS", "CPUUtilization", "ClusterName", var.cluster_name, "ServiceName", local.front, { label = "frontend" }],
            ["...", local.back, { label = "backend" }],
          ]
          annotations = { horizontal = [{ value = var.cpu_target, label = "objetivo de escalado" }] }
        }
      },
      {
        type = "metric", x = 8, y = 8, width = 8, height = 6
        properties = {
          title = "Memoria de los servicios ECS (%)", region = var.region, stat = "Average", period = 60, view = "timeSeries"
          metrics = [
            ["AWS/ECS", "MemoryUtilization", "ClusterName", var.cluster_name, "ServiceName", local.front, { label = "frontend" }],
            ["...", local.back, { label = "backend" }],
          ]
        }
      },
      {
        type = "metric", x = 16, y = 8, width = 8, height = 6
        properties = {
          title = "Tareas en ejecución (autoescalado)", region = var.region, stat = "Average", period = 60, view = "timeSeries"
          metrics = [
            ["ECS/ContainerInsights", "RunningTaskCount", "ClusterName", var.cluster_name, "ServiceName", local.front, { label = "frontend" }],
            ["...", local.back, { label = "backend" }],
          ]
        }
      },
      {
        type = "metric", x = 0, y = 14, width = 8, height = 6
        properties = {
          title = "RDS: CPU (%) y conexiones", region = var.region, period = 60, view = "timeSeries"
          metrics = [
            ["AWS/RDS", "CPUUtilization", "DBInstanceIdentifier", var.db_identifier, { stat = "Average", label = "CPU %" }],
            [".", "DatabaseConnections", ".", ".", { stat = "Maximum", label = "Conexiones", yAxis = "right" }],
          ]
        }
      },
      {
        type = "metric", x = 8, y = 14, width = 8, height = 6
        properties = {
          title = "Lambda de Excel: invocaciones, errores y duración", region = var.region, period = 300, view = "timeSeries"
          metrics = [
            ["AWS/Lambda", "Invocations", "FunctionName", var.lambda_function_name, { stat = "Sum", label = "Invocaciones" }],
            [".", "Errors", ".", ".", { stat = "Sum", label = "Errores" }],
            [".", "Duration", ".", ".", { stat = "Average", label = "Duración ms", yAxis = "right" }],
          ]
        }
      },
      {
        type = "alarm", x = 16, y = 14, width = 8, height = 6
        properties = {
          title  = "Estado de las alarmas"
          alarms = [for a in aws_cloudwatch_metric_alarm.this : a.arn]
        }
      },
    ]
  })
}

# ---------------------------------------------------------------- Presupuesto

resource "aws_budgets_budget" "monthly" {
  count = var.enable_budget ? 1 : 0

  name         = "${var.name}-mensual"
  budget_type  = "COST"
  limit_amount = tostring(var.monthly_budget_usd)
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  dynamic "notification" {
    for_each = var.alarm_email == "" ? [] : [50, 80, 100]
    content {
      comparison_operator        = "GREATER_THAN"
      threshold                  = notification.value
      threshold_type             = "PERCENTAGE"
      notification_type          = "ACTUAL"
      subscriber_email_addresses = [var.alarm_email]
    }
  }

  dynamic "notification" {
    for_each = var.alarm_email == "" ? [] : [100]
    content {
      comparison_operator        = "GREATER_THAN"
      threshold                  = notification.value
      threshold_type             = "PERCENTAGE"
      notification_type          = "FORECASTED"
      subscriber_email_addresses = [var.alarm_email]
    }
  }
}
