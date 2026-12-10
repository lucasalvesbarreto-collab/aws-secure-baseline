# =============================================================================
# providers.tf — configura COMO o Terraform conversa com a AWS (ou o emulador)
# =============================================================================
# Truque usado aqui: EXPRESSÃO CONDICIONAL (o "if" do Terraform)
#   condição ? valor_se_verdadeiro : valor_se_falso
# E o valor especial "null" significa "não preencher este campo" — o provider
# age como se a linha nem existisse e segue o comportamento padrão.

provider "aws" {
  region = var.aws_region

  # --- Credenciais ----------------------------------------------------------
  # Modo emulador: o MiniStack aceita qualquer chave; "test" é a convenção.
  #   Não é segredo nenhum — é um valor público de teste.
  # Modo AWS real: null -> o provider busca as credenciais sozinho
  #   (variáveis de ambiente, perfil SSO do AWS CLI...). Credencial real
  #   NUNCA é escrita no código.
  access_key = var.use_local_emulator ? "test" : null
  secret_key = var.use_local_emulator ? "test" : null

  # --- Ajustes que só fazem sentido no emulador ----------------------------
  # skip_credentials_validation: não testar as credenciais antes de começar.
  # skip_metadata_api_check: não procurar credenciais no "metadata service"
  #   (endereço especial que só existe dentro de máquinas EC2).
  # s3_use_path_style: usar endereços no formato http://host/bucket em vez de
  #   http://bucket.host — o segundo formato exige DNS, que o emulador local
  #   não tem.
  # Na AWS real, os três ficam "false" (comportamento normal).
  skip_credentials_validation = var.use_local_emulator
  skip_metadata_api_check     = var.use_local_emulator
  s3_use_path_style           = var.use_local_emulator

  # --- Endpoints: PARA ONDE mandar cada chamada de API ----------------------
  # "dynamic" cria blocos de forma condicional/repetida. Funciona assim:
  #   for_each = lista -> o bloco "content" é gerado UMA vez para cada item.
  #   Lista com 1 item  -> bloco endpoints criado (modo emulador).
  #   Lista vazia []    -> bloco não existe (AWS real usa os endereços oficiais).
  # Dentro do content, "endpoints.value" é o item atual da lista
  # (aqui, a URL do emulador).
  dynamic "endpoints" {
    for_each = var.use_local_emulator ? [var.emulator_endpoint] : []

    content {
      s3         = endpoints.value # bucket do state (etapa 1)
      sts        = endpoints.value # "quem sou eu?" (data aws_caller_identity)
      iam        = endpoints.value # usuários, roles e políticas (etapa 3)
      ec2        = endpoints.value # VPC, sub-redes, security groups (etapa 2)
      cloudtrail = endpoints.value # trilha de auditoria (etapa 5)
      logs       = endpoints.value # CloudWatch Logs (etapa 5)
    }
  }

  # default_tags: etiquetas aplicadas AUTOMATICAMENTE em todo recurso criado
  # por este provider. Em empresa, tags são usadas para:
  #   - saber quem é dono de cada recurso (responsabilidade);
  #   - separar custos por projeto (FinOps);
  #   - encontrar recursos "órfãos" criados fora do Terraform (tudo que NÃO
  #     tem a tag ManagedBy=terraform foi criado na mão — ponto de auditoria).
  default_tags {
    tags = {
      Project     = var.project_name
      Environment = "shared" # o bucket de state serve a todos os ambientes
      ManagedBy   = "terraform"
      Owner       = var.owner
      Component   = "bootstrap"
    }
  }
}
