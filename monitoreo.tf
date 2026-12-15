# =============================================================================
# monitoreo.tf: recurso habilitado o deshabilitado por condición
# (count = condición ? 1 : 0).
# En qa y prod se vigila que ningún backend quede fuera de servicio; en dev
# no se crea para no generar ruido mientras se prueba.
# =============================================================================

resource "aws_cloudwatch_metric_alarm" "backends_no_saludables" {
  count = local.es_dev ? 0 : 1

  alarm_name          = format("%s-backends-no-saludables", local.prefijo)
  alarm_description   = format("Hay backends fuera de servicio en %s", upper(var.environment))
  namespace           = "AWS/ApplicationELB"
  metric_name         = "UnHealthyHostCount"
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 2
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"

  dimensions = {
    LoadBalancer = aws_lb.this["api"].arn_suffix
    TargetGroup  = aws_lb_target_group.this["api"].arn_suffix
  }
}
