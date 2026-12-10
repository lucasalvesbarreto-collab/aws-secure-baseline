# =============================================================================
# modules/github-oidc/versions.tf
# =============================================================================
# Mesmo padrão do módulo de rede: declara o provider, não configura.

terraform {
  required_version = ">= 1.10.0, < 2.0.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}
