# =============================================================================
# global/identity/outputs.tf
# =============================================================================

output "running_mode" {
  description = "Contra qual ambiente este state foi aplicado."
  value       = var.use_local_emulator ? "EMULADOR LOCAL (MiniStack)" : "AWS REAL"
}

output "oidc_provider_arn" {
  description = "ARN do provedor OIDC do GitHub."
  value       = module.github_oidc.oidc_provider_arn
}

output "plan_role_arn" {
  description = "Vai para a variável AWS_PLAN_ROLE_ARN do repositório (etapa 4)."
  value       = module.github_oidc.plan_role_arn
}

output "apply_role_arn" {
  description = "Vai para a variável AWS_APPLY_ROLE_ARN do repositório (etapa 4)."
  value       = module.github_oidc.apply_role_arn
}
