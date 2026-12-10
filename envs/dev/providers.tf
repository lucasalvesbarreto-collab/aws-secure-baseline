# =============================================================================
# envs/dev/providers.tf — mesma lógica do bootstrap (emulador x AWS real)
# =============================================================================
# As explicações linha por linha estão em bootstrap/providers.tf.
# Diferenças aqui: as tags Environment e Component.

provider "aws" {
  region = var.aws_region

  access_key = var.use_local_emulator ? "test" : null
  secret_key = var.use_local_emulator ? "test" : null

  skip_credentials_validation = var.use_local_emulator
  skip_metadata_api_check     = var.use_local_emulator
  s3_use_path_style           = var.use_local_emulator

  dynamic "endpoints" {
    for_each = var.use_local_emulator ? [var.emulator_endpoint] : []

    content {
      s3         = endpoints.value
      sts        = endpoints.value
      iam        = endpoints.value
      ec2        = endpoints.value
      cloudtrail = endpoints.value
      logs       = endpoints.value
    }
  }

  default_tags {
    tags = {
      Project     = var.project_name
      Environment = var.environment
      ManagedBy   = "terraform"
      Owner       = var.owner
      Component   = "network"
    }
  }
}
