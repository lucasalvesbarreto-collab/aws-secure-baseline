# =============================================================================
# global/identity/main.tf — chama o módulo de OIDC
# =============================================================================

# Quem sou eu? Para montar o nome do bucket do state sem digitá-lo.
data "aws_caller_identity" "current" {}

locals {
  # Mesma regra de nome usada no bootstrap: <projeto>-tfstate-<id da conta>.
  # Convenção de nomes consistente = dá para CALCULAR o nome em vez de
  # copiar e colar (e errar) entre pastas.
  state_bucket_name = "${var.project_name}-tfstate-${data.aws_caller_identity.current.account_id}"

  # Formato de ARN de bucket S3: arn:aws:s3:::NOME (sem região nem conta,
  # porque nomes de bucket são globais).
  state_bucket_arn = "arn:aws:s3:::${local.state_bucket_name}"

  # Bucket de logs (etapa 5), mesma convenção: <projeto>-logs-<id da conta>.
  logs_bucket_arn = "arn:aws:s3:::${var.project_name}-logs-${data.aws_caller_identity.current.account_id}"
}

module "github_oidc" {
  source = "../../modules/github-oidc"

  name_prefix       = var.project_name
  github_owner      = var.github_owner
  github_repo       = var.github_repo
  apply_environment = var.apply_environment
  state_bucket_arn  = local.state_bucket_arn
  logs_bucket_arn   = local.logs_bucket_arn
  allowed_region    = var.aws_region
}
