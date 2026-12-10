# =============================================================================
# modules/github-oidc/outputs.tf
# =============================================================================
# Os ARNs das roles vão para o workflow do GitHub Actions na etapa 4.
# ARN não é segredo (sem o token OIDC válido, ninguém assume a role),
# mas guardá-los como "Variables" do repositório deixa o workflow limpo.

output "oidc_provider_arn" {
  description = "ARN do provedor OIDC do GitHub."
  value       = aws_iam_openid_connect_provider.github.arn
}

output "plan_role_arn" {
  description = "ARN da role de PLAN (somente leitura)."
  value       = aws_iam_role.plan.arn
}

output "apply_role_arn" {
  description = "ARN da role de APPLY (escrita mínima, só no Environment aprovado)."
  value       = aws_iam_role.apply.arn
}
