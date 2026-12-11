# =============================================================================
# global/audit/versions.tf — trilha de auditoria da conta (etapa 5)
# =============================================================================
# Por que "global/"? O CloudTrail registra a CONTA inteira (todas as regiões),
# não um ambiente. E, como o identity, este state é aplicado só por você:
# a role do pipeline não alcança "global/*" no bucket de state e tem Deny
# explícito em cloudtrail:* (não consegue desligar a própria vigilância).

terraform {
  required_version = ">= 1.10.0, < 2.0.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # Configuração parcial: terraform init -backend-config=backend-emulator.hcl
  backend "s3" {}
}
