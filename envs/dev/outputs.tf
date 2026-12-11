# =============================================================================
# envs/dev/outputs.tf — repassa as saídas do módulo para o terminal
# =============================================================================
# Sintaxe para ler a saída de um módulo: module.<NOME_DO_BLOCO>.<NOME_DO_OUTPUT>

output "running_mode" {
  description = "Contra qual ambiente este state foi aplicado."
  value       = var.use_local_emulator ? "EMULADOR LOCAL (MiniStack)" : "AWS REAL"
}

output "vpc_id" {
  description = "ID da VPC de dev."
  value       = module.network.vpc_id
}

output "public_subnet_ids" {
  description = "Sub-redes públicas por AZ."
  value       = module.network.public_subnet_ids
}

output "private_subnet_ids" {
  description = "Sub-redes privadas por AZ."
  value       = module.network.private_subnet_ids
}

output "app_security_group_id" {
  description = "Security group da aplicação."
  value       = module.network.app_security_group_id
}

output "s3_endpoint_id" {
  description = "Gateway Endpoint do S3."
  value       = module.network.s3_endpoint_id
}

output "flow_log_id" {
  description = "ID do VPC Flow Log da VPC de dev (etapa 5)."
  value       = module.network.flow_log_id
}
