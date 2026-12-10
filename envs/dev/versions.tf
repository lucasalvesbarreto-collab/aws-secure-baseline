# =============================================================================
# envs/dev/versions.tf — versões + BACKEND REMOTO
# =============================================================================
# envs/dev é um "ROOT MODULE": a pasta onde você roda terraform init/plan/apply.
# Ele configura o provider, guarda o state e CHAMA os módulos reutilizáveis.
# No futuro, envs/staging e envs/prod serão cópias pequenas desta pasta,
# chamando o MESMO módulo de rede com valores diferentes.

terraform {
  required_version = ">= 1.10.0, < 2.0.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # ---------------------------------------------------------------------------
  # BACKEND S3 com "configuração parcial" (partial configuration)
  # ---------------------------------------------------------------------------
  # O bloco está VAZIO de propósito. Os valores (bucket, região, endpoints...)
  # vêm de um arquivo passado no init:
  #   terraform init -backend-config=backend-emulator.hcl   (MiniStack)
  #   terraform init -backend-config=backend-aws.hcl        (AWS real)
  # Vantagens:
  #   1. O mesmo código serve para o emulador e para a AWS: troca só o arquivo.
  #   2. O backend não aceita variáveis, então esta é a forma "oficial" de
  #      parametrizá-lo.
  #   3. Em empresa, o pipeline injeta esses valores; o código não muda.
  backend "s3" {}
}
