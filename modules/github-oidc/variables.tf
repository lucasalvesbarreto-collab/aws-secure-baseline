# =============================================================================
# modules/github-oidc/variables.tf
# =============================================================================

variable "name_prefix" {
  type        = string
  description = "Prefixo dos nomes das roles e políticas. Ex.: aws-secure-baseline"
}

variable "github_owner" {
  type        = string
  description = "Dono do repositório no GitHub (usuário ou organização)."

  # Regras de nome de usuário do GitHub: letras, números e hífen.
  # Validar evita um erro sutil e perigoso: um "*" aqui faria a confiança
  # aceitar QUALQUER dono de repositório (ver main.tf, item 2).
  validation {
    condition     = can(regex("^[A-Za-z0-9-]+$", var.github_owner))
    error_message = "github_owner aceita só letras, números e hífen (sem curingas como *)."
  }
}

variable "github_repo" {
  type        = string
  description = "Nome do repositório no GitHub."

  validation {
    condition     = can(regex("^[A-Za-z0-9._-]+$", var.github_repo))
    error_message = "github_repo aceita só letras, números, ponto, hífen e sublinhado (sem curingas como *)."
  }
}

variable "apply_environment" {
  type        = string
  description = "Nome do Environment do GitHub cujos jobs podem assumir a role de APPLY (configurado com aprovação na etapa 4)."
  default     = "dev"
}

variable "state_bucket_arn" {
  type        = string
  description = "ARN do bucket S3 do state (criado no bootstrap)."
}

variable "logs_bucket_arn" {
  type        = string
  description = "ARN do bucket central de logs (etapa 5). O pipeline recebe Deny explícito para alterá-lo."

  validation {
    condition     = startswith(var.logs_bucket_arn, "arn:aws:s3:::")
    error_message = "logs_bucket_arn deve ser o ARN de um bucket S3 (arn:aws:s3:::nome)."
  }
}

variable "allowed_region" {
  type        = string
  description = "Única região onde a role de apply pode criar/alterar recursos de rede."
}

variable "max_session_duration" {
  type        = number
  description = "Duração máxima, em segundos, das credenciais temporárias geradas pelas roles."
  default     = 3600 # 1 hora: o suficiente para um pipeline; credencial vazada expira rápido

  validation {
    condition     = var.max_session_duration >= 900 && var.max_session_duration <= 3600
    error_message = "Use entre 900 (15 min) e 3600 (1 hora) segundos."
  }
}

variable "tags" {
  type        = map(string)
  description = "Tags extras para os recursos do módulo."
  default     = {}
}
