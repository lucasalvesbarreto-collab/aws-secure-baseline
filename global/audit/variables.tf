# =============================================================================
# global/audit/variables.tf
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
  description = "Região \"casa\" da trilha (ela registra TODAS as regiões)."
  default     = "us-east-1"
}

variable "project_name" {
  type        = string
  description = "Nome do projeto. Define os nomes calculados: <projeto>-trail, <projeto>-logs-<conta>, <projeto>-tfstate-<conta>."
  default     = "aws-secure-baseline"
}

variable "owner" {
  type        = string
  description = "Responsável pelos recursos."
  default     = "lucas"
}
