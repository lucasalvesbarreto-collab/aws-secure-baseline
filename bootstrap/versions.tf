# =============================================================================
# versions.tf — "contrato" de versões do projeto
# =============================================================================
# Por que um arquivo só para isso? Convenção de mercado: quem abre o projeto
# encontra rapidamente QUAIS versões de Terraform e de providers ele exige.

terraform {
  # Versão mínima do próprio Terraform (o binário que você instalou).
  # 1.10 é o mínimo porque foi nela que surgiu o "use_lockfile" (trava do state
  # direto no S3, sem precisar de DynamoDB), que vamos usar no backend.
  # O "< 2.0.0" evita que uma futura versão 2 (com mudanças incompatíveis)
  # seja usada sem você revisar o código antes.
  required_version = ">= 1.10.0, < 2.0.0"

  required_providers {
    # "aws" é o nome local que usamos no código (ex.: provider "aws" {...}).
    aws = {
      # Endereço no Terraform Registry: organização "hashicorp", provider "aws".
      source = "hashicorp/aws"

      # "~> 6.0" significa: qualquer 6.x (6.0, 6.10, 6.62...), mas NUNCA 7.0.
      # Versões "major" (6 → 7) trazem mudanças que quebram código; versões
      # "minor" (6.1 → 6.2) só adicionam recursos. Fixar a major é boa prática.
      # A versão exata baixada fica registrada no .terraform.lock.hcl.
      version = "~> 6.0"
    }
  }
}
