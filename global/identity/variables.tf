# =============================================================================
# global/identity/variables.tf
# =============================================================================

variable "use_local_emulator" {
  type        = bool
  description = "true = MiniStack local; false = AWS real."
  default     = true
}

variable "emulator_endpoint" {
  type        = string
  description = "Endereço do emulador local."
  default     = "http://localhost:4566"
}

variable "aws_region" {
  type        = string
  description = "Região AWS (também é a única região liberada para a role de apply)."
  default     = "us-east-1"
}

variable "project_name" {
  type        = string
  description = "Nome do projeto (prefixo dos recursos e do bucket de state)."
  default     = "aws-secure-baseline"
}

variable "owner" {
  type        = string
  description = "Responsável pelos recursos."
  default     = "lucas"
}

variable "github_owner" {
  type        = string
  description = "Seu usuário do GitHub."
}

variable "github_repo" {
  type        = string
  description = "Nome do repositório deste projeto no GitHub."
  default     = "aws-secure-baseline"
}

variable "apply_environment" {
  type        = string
  description = "Environment do GitHub que poderá usar a role de apply."
  default     = "dev"
}
