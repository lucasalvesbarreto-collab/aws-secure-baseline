# =============================================================================
# outputs.tf — as "saídas" do módulo
# =============================================================================
# Outputs aparecem no terminal ao final do "terraform apply" e podem ser lidos
# depois com "terraform output". Servem para passar informação adiante —
# aqui, os dados que as próximas etapas do projeto vão precisar.

output "state_bucket_name" {
  description = "Nome do bucket S3 que guarda o state do projeto."
  value       = aws_s3_bucket.tfstate.bucket
}

output "state_bucket_arn" {
  description = "ARN do bucket (usado nas políticas IAM da role do GitHub Actions, na fase de OIDC)."
  value       = aws_s3_bucket.tfstate.arn
}

output "logs_bucket_name" {
  description = "Nome do bucket central de logs (CloudTrail, Flow Logs, acessos ao state)."
  value       = aws_s3_bucket.logs.bucket
}

output "logs_bucket_arn" {
  description = "ARN do bucket de logs (destino dos VPC Flow Logs em envs/dev)."
  value       = aws_s3_bucket.logs.arn
}

output "aws_region" {
  description = "Região onde o bucket foi criado."
  value       = var.aws_region
}

output "running_mode" {
  description = "Mostra contra qual ambiente este state foi aplicado."
  value       = var.use_local_emulator ? "EMULADOR LOCAL (MiniStack)" : "AWS REAL"
}

# -----------------------------------------------------------------------------
# Bloco de backend pronto para a etapa 2.
# -----------------------------------------------------------------------------
# Detalhe importante: o bloco "backend" do Terraform NÃO aceita variáveis
# (ele é lido antes de qualquer variável existir). Por isso geramos aqui o
# texto pronto, já preenchido, em duas versões — e o output escolhe a certa.
# <<-EOT ... EOT é um "heredoc": texto de várias linhas. O "-" permite indentar.
locals {
  backend_aws = <<-EOT
    terraform {
      backend "s3" {
        bucket       = "${aws_s3_bucket.tfstate.bucket}"
        key          = "envs/dev/network/terraform.tfstate"
        region       = "${var.aws_region}"
        encrypt      = true
        use_lockfile = true
      }
    }
  EOT

  # Versão para o emulador: os mesmos ajustes do providers.tf, mais
  # skip_requesting_account_id e skip_s3_checksum, que evitam chamadas que um
  # emulador S3 pode não implementar.
  backend_emulator = <<-EOT
    terraform {
      backend "s3" {
        bucket       = "${aws_s3_bucket.tfstate.bucket}"
        key          = "envs/dev/network/terraform.tfstate"
        region       = "${var.aws_region}"
        use_lockfile = true

        access_key = "test"
        secret_key = "test"
        endpoints = {
          s3  = "${var.emulator_endpoint}"
          sts = "${var.emulator_endpoint}"
        }
        use_path_style              = true
        skip_credentials_validation = true
        skip_requesting_account_id  = true
        skip_metadata_api_check     = true
        skip_s3_checksum            = true
      }
    }
  EOT
}

output "backend_config_example" {
  description = "Bloco de backend pronto para colar nas próximas etapas (troque a key)."
  value       = var.use_local_emulator ? local.backend_emulator : local.backend_aws
}
