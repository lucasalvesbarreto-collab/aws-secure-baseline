# =============================================================================
# modules/network/variables.tf — as entradas do módulo de rede
# =============================================================================

variable "name" {
  type        = string
  description = "Prefixo dos nomes (tag Name) de todos os recursos. Ex.: aws-secure-baseline-dev"
}

variable "vpc_cidr" {
  type        = string
  description = "Faixa de IPs da VPC em notação CIDR. Ex.: 10.0.0.0/16"
  default     = "10.0.0.0/16"

  # Duas validações em uma condição, ligadas por && ("e"):
  #   1) can(cidrhost(...)): cidrhost calcula um IP dentro da faixa; se o texto
  #      não for um CIDR válido, ele dá erro, e can() transforma o erro em false.
  #   2) O tamanho da máscara (o número depois da "/") precisa estar entre 16 e 20.
  #      split("/", "10.0.0.0/16") -> ["10.0.0.0", "16"]; [1] pega o "16";
  #      tonumber converte o texto "16" no número 16.
  #   Por que 16 a 20? A AWS aceita VPC de /16 até /28. Este módulo divide a
  #   VPC em sub-redes 8 bits menores (/16 -> /24). Partindo de /20, as
  #   sub-redes ficam /28, que é o menor tamanho que a AWS permite.
  validation {
    condition = (
      can(cidrhost(var.vpc_cidr, 0)) &&
      tonumber(split("/", var.vpc_cidr)[1]) >= 16 &&
      tonumber(split("/", var.vpc_cidr)[1]) <= 20
    )
    error_message = "vpc_cidr deve ser um CIDR válido com máscara entre /16 e /20 (ex.: 10.0.0.0/16)."
  }
}

variable "azs" {
  type        = list(string)
  description = "Zonas de disponibilidade (AZs) usadas. Uma sub-rede pública e uma privada em cada."
  default     = ["us-east-1a", "us-east-1b"]

  # Alta disponibilidade: uma AZ é um datacenter (ou grupo deles) isolado.
  # Com 2 AZs, se uma cair, a outra continua. Exigir no mínimo 2 transforma
  # essa boa prática em regra — ninguém cria uma rede frágil "sem querer".
  validation {
    condition     = length(var.azs) >= 2
    error_message = "Informe pelo menos 2 zonas de disponibilidade (alta disponibilidade)."
  }
}

variable "enable_s3_gateway_endpoint" {
  type        = bool
  description = "Cria um VPC Gateway Endpoint para o S3 (gratuito), dando acesso ao S3 a partir das sub-redes privadas sem passar pela internet."
  default     = true
}

variable "tags" {
  type        = map(string)
  description = "Tags extras aplicadas a todos os recursos do módulo (somam-se às default_tags do provider)."
  default     = {}
}

variable "flow_logs_bucket_arn" {
  type        = string
  description = "ARN do bucket S3 que recebe os VPC Flow Logs (o bucket de logs criado no bootstrap)."

  # Sem default de propósito: rede sem flow log não deve ser possível.
  # Quem chama o módulo é OBRIGADO a dizer para onde vão os logs.
  validation {
    condition     = startswith(var.flow_logs_bucket_arn, "arn:aws:s3:::")
    error_message = "flow_logs_bucket_arn deve ser o ARN de um bucket S3 (arn:aws:s3:::nome-do-bucket)."
  }
}
