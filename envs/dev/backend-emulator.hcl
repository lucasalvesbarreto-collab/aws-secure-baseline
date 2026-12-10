# =============================================================================
# backend-emulator.hcl — onde guardar o state quando usando o MiniStack
# =============================================================================
# Uso: terraform init -backend-config=backend-emulator.hcl
# Não há segredo aqui: "test" é a credencial pública de emuladores.

# O bucket criado na etapa 1 (o sufixo é o ID da conta fictícia do MiniStack).
bucket = "aws-secure-baseline-tfstate-000000000000"

# "Caminho" do arquivo de state dentro do bucket. Cada ambiente e componente
# tem a sua key — assim o state da rede de dev nunca se mistura com outro.
key = "envs/dev/network/terraform.tfstate"

region = "us-east-1"

# encrypt: pede ao S3 para criptografar o arquivo de state ao gravar.
encrypt = true

# Trava nativa no S3: enquanto alguém roda apply, um arquivo .tflock fica no
# bucket e impede outra execução simultânea (que corromperia o state).
use_lockfile = true

# --- Ajustes do emulador (os mesmos do provider) ---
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
