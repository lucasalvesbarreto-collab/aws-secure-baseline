# =============================================================================
# global/audit/outputs.tf
# =============================================================================

output "trail_arn" {
  description = "ARN da trilha (usado em: aws cloudtrail validate-logs --trail-arn ...)."
  value       = aws_cloudtrail.this.arn
}

output "trail_s3_location" {
  description = "Onde os eventos são gravados."
  value       = "s3://${local.logs_bucket_name}/cloudtrail/AWSLogs/${local.account_id}/"
}

output "running_mode" {
  description = "Mostra contra qual ambiente este state foi aplicado."
  value       = var.use_local_emulator ? "EMULADOR LOCAL (MiniStack)" : "AWS REAL"
}
