# =============================================================================
# global/audit/main.tf — CloudTrail: "quem fez o quê, quando e de onde"
# =============================================================================
# Toda chamada de API na conta (criar VPC, assumir role, ler o state...) vira
# um evento com: identidade, IP de origem, horário, parâmetros e resultado.
# É a PRIMEIRA fonte consultada em qualquer investigação na AWS, e o que o
# Wazuh lê para gerar alertas (módulo aws-s3 do Wazuh, tipo "cloudtrail").
#
# Dois tipos de evento:
#   Management events -> o "plano de controle": criar, alterar, apagar
#                        recursos, logins, AssumeRole. Primeira trilha: grátis.
#   Data events       -> o "plano de dados": ler/gravar OBJETOS no S3.
#                        Pagos por volume; ligamos SÓ no bucket de state.
# =============================================================================

data "aws_caller_identity" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id

  # Convenções de nome do bootstrap (calculadas, não copiadas).
  # trail_name precisa ser IGUAL ao local.trail_name de bootstrap/logs.tf:
  # a bucket policy de logs só aceita entregas desta trilha.
  trail_name        = "${var.project_name}-trail"
  logs_bucket_name  = "${var.project_name}-logs-${local.account_id}"
  state_bucket_name = "${var.project_name}-tfstate-${local.account_id}"
}

resource "aws_cloudtrail" "this" {
  #checkov:skip=CKV_AWS_35:SSE-S3 no bucket de logs por custo (KMS ~US$1/mes + requisicoes). A integridade e garantida pela validacao de arquivos (digest). Melhoria v2: KMS dedicada.
  #checkov:skip=CKV_AWS_252:Sem SNS: o consumo dos eventos sera feito pelo Wazuh lendo o bucket, nao por notificacao a cada arquivo.
  #checkov:skip=CKV2_AWS_10:Integracao com CloudWatch Logs custa por GB ingerido; os alertas virao do Wazuh (projeto attack-detection-lab).

  name           = local.trail_name
  s3_bucket_name = local.logs_bucket_name
  s3_key_prefix  = "cloudtrail" # grava em cloudtrail/AWSLogs/<conta>/...

  # Registra TODAS as regiões. Atacantes adoram criar recursos numa região
  # que ninguém olha (ex.: mineração de criptomoeda em ap-south-2).
  is_multi_region_trail = true

  # Eventos de serviços globais (IAM, STS, CloudFront) — sem isto, a criação
  # de um usuário IAM malicioso não apareceria na trilha.
  include_global_service_events = true

  # VALIDAÇÃO DE INTEGRIDADE: a cada hora o CloudTrail grava um "digest"
  # assinado com o hash de todos os arquivos daquela hora. Se alguém editar
  # ou apagar um arquivo de log, o comando abaixo acusa:
  #   aws cloudtrail validate-logs --trail-arn <ARN> --start-time <data>
  # Em perícia, é o que torna o log uma EVIDÊNCIA confiável.
  enable_log_file_validation = true

  enable_logging = true

  # Seletor de eventos: o que a trilha registra.
  event_selector {
    read_write_type           = "All" # leituras e escritas
    include_management_events = true

    # Data events SÓ do bucket de state: cada GetObject/PutObject no state
    # aparece com a identidade IAM de quem fez. Pergunta que isto responde:
    # "alguém além da role do pipeline leu o state esta semana?"
    # A barra no final = "todos os objetos deste bucket".
    data_resource {
      type   = "AWS::S3::Object"
      values = ["arn:aws:s3:::${local.state_bucket_name}/"]
    }
  }
}
