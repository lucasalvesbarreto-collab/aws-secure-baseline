# =============================================================================
# modules/network/versions.tf
# =============================================================================
# Um MÓDULO é uma pasta de código Terraform reutilizável — como uma "função":
# recebe entradas (variables), cria recursos e devolve saídas (outputs).
#
# Regra importante: módulo DECLARA de quais providers precisa, mas NÃO
# CONFIGURA o provider (não tem bloco provider "aws" { region = ... }).
# Quem configura é quem CHAMA o módulo (o "root module", em envs/dev).
# Assim o mesmo módulo serve para dev, staging, prod, emulador ou AWS real.

terraform {
  required_version = ">= 1.10.0, < 2.0.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}
