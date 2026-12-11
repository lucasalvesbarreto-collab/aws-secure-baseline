# =============================================================================
# global/audit/providers.tf — mesma lógica dos outros root modules
# =============================================================================
# Explicações linha por linha em bootstrap/providers.tf.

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
      cloudtrail = endpoints.value
    }
  }

  default_tags {
    tags = {
      Project     = var.project_name
      Environment = "shared"
      ManagedBy   = "terraform"
      Owner       = var.owner
      Component   = "audit"
    }
  }
}
