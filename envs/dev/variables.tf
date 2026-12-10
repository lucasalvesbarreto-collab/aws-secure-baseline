# =============================================================================
# envs/dev/variables.tf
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
  description = "Região AWS."
  default     = "us-east-1"
}

variable "project_name" {
  type        = string
  description = "Nome do projeto (prefixo dos recursos)."
  default     = "aws-secure-baseline"
}

variable "environment" {
  type        = string
  description = "Nome do ambiente."
  default     = "dev"

  # contains(lista, valor): true se o valor estiver na lista.
  # Impede erros de digitação como "dve" ou "producao" virarem um ambiente novo.
  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment deve ser dev, staging ou prod."
  }
}

variable "owner" {
  type        = string
  description = "Responsável pelos recursos."
  default     = "lucas"
}

variable "vpc_cidr" {
  type        = string
  description = "Faixa de IPs da VPC deste ambiente."
  default     = "10.0.0.0/16"
}

variable "azs" {
  type        = list(string)
  description = "Zonas de disponibilidade."
  default     = ["us-east-1a", "us-east-1b"]
}

variable "enable_s3_gateway_endpoint" {
  type        = bool
  description = "Cria o Gateway Endpoint do S3 nas sub-redes privadas."
  default     = true
}
