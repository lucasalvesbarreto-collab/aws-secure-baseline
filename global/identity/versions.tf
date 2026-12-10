# =============================================================================
# global/identity/versions.tf
# =============================================================================
# Por que "global/" e não "envs/"?
#   - O provedor OIDC é único por conta AWS: não pertence a dev nem a prod.
#   - Este state define as PERMISSÕES do pipeline. Ele fica separado
#     (key global/identity/...) e é aplicado só por você, à mão.
#     A role de apply só alcança "envs/*" no bucket (ver o módulo).

terraform {
  required_version = ">= 1.10.0, < 2.0.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # Configuração parcial, igual ao envs/dev:
  #   terraform init -backend-config=backend-emulator.hcl
  backend "s3" {}
}
