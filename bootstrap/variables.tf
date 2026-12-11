# =============================================================================
# variables.tf — as "entradas" do módulo
# =============================================================================
# Variável = parâmetro. Permite reaproveitar o mesmo código mudando só os
# valores (no arquivo terraform.tfvars). Cada variável tem:
#   type        -> o tipo de dado aceito (string, number, bool, list...)
#   description -> documentação (aparece em ferramentas e no terraform-docs)
#   default     -> valor usado se você não informar nenhum (opcional)
#   validation  -> regra que BLOQUEIA valores inválidos antes de chegar na AWS

# -----------------------------------------------------------------------------
# Modo emulador (MiniStack) x AWS real
# -----------------------------------------------------------------------------
# O MESMO código serve para os dois mundos. Basta trocar esta variável:
#   true  -> o Terraform conversa com o MiniStack rodando no seu Docker
#   false -> o Terraform conversa com a AWS de verdade (quando tiver conta)
# Isso é uma prática real de mercado: testar infraestrutura localmente
# (sem custo e sem risco) antes de aplicar na nuvem.
variable "use_local_emulator" {
  type        = bool
  description = "true = usar o emulador local (MiniStack); false = usar a AWS real."
  default     = true
}

variable "emulator_endpoint" {
  type        = string
  description = "Endereço HTTP do emulador local."
  default     = "http://localhost:4566"
}

# -----------------------------------------------------------------------------
# Parâmetros do projeto
# -----------------------------------------------------------------------------
variable "aws_region" {
  type        = string
  description = "Região AWS onde o bucket de state será criado."

  # us-east-1 (Virgínia do Norte): região mais barata e onde todo serviço
  # novo chega primeiro. Para laboratório é a melhor escolha.
  # sa-east-1 (São Paulo) custa mais caro; faria sentido em produção real
  # por latência ou exigência de manter dados no Brasil.
  default = "us-east-1"
}

variable "project_name" {
  type        = string
  description = "Prefixo usado no nome dos recursos (minúsculas, números e hífen)."
  default     = "aws-secure-baseline"

  # Nomes de bucket S3 só aceitam minúsculas, números e hífen.
  # Validar aqui faz o erro aparecer no "terraform plan", com uma mensagem
  # clara, em vez de um erro confuso da API da AWS no meio do "apply".
  validation {
    # regex(...) testa o padrão; can(...) devolve true/false em vez de erro.
    #   ^[a-z0-9]   -> começa com letra minúscula ou número
    #   [a-z0-9-]*  -> depois, qualquer quantidade de minúsculas, números ou hífen
    #   $           -> fim do texto
    condition     = can(regex("^[a-z0-9][a-z0-9-]*$", var.project_name))
    error_message = "Use apenas letras minúsculas, números e hífen, começando por letra ou número."
  }
}

variable "owner" {
  type        = string
  description = "Responsável pelos recursos (vai na tag Owner)."
  default     = "lucas"
}

variable "noncurrent_version_retention_days" {
  type        = number
  description = "Por quantos dias manter versões ANTIGAS do state antes de apagá-las."
  default     = 90

  validation {
    # Menos de 30 dias é arriscado: você pode só perceber um problema no state
    # depois de algumas semanas e não ter mais a versão boa para restaurar.
    condition     = var.noncurrent_version_retention_days >= 30
    error_message = "Mantenha pelo menos 30 dias de versões antigas para poder recuperar o state."
  }
}

variable "log_retention_days" {
  type        = number
  description = "Por quantos dias manter os logs de auditoria (CloudTrail, Flow Logs, acessos ao state) antes de expirarem."
  default     = 365

  validation {
    # Menos de 90 dias inviabiliza investigar incidentes descobertos tarde.
    # Muitas normas (ex.: PCI DSS) pedem 1 ano de retenção de logs de auditoria.
    condition     = var.log_retention_days >= 90
    error_message = "Mantenha os logs por pelo menos 90 dias (recomendado: 365)."
  }
}
