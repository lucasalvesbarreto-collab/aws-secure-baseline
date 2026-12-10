# Backend do state de identidade no MiniStack.
# Uso: terraform init -backend-config=backend-emulator.hcl
# Repare na key: "global/", FORA do "envs/" que o pipeline consegue acessar.

bucket       = "aws-secure-baseline-tfstate-000000000000"
key          = "global/identity/terraform.tfstate"
region       = "us-east-1"
encrypt      = true
use_lockfile = true

access_key = "test"
secret_key = "test"

endpoints = {
  s3  = "http://localhost:4566"
  sts = "http://localhost:4566"
}

use_path_style              = true
skip_credentials_validation = true
skip_requesting_account_id  = true
skip_metadata_api_check     = true
skip_s3_checksum            = true
