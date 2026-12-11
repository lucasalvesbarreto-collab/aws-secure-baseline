# =============================================================================
# logs.tf — bucket CENTRAL de logs de auditoria (etapa 5)
# =============================================================================
# Por que fica no bootstrap, junto do bucket de state?
#   1. Ele é FUNDAÇÃO, como o state: os outros stacks dependem dele
#      (CloudTrail em global/audit, Flow Logs em envs/dev).
#   2. O logging de acesso do bucket de state (CKV_AWS_18) precisa apontar
#      para este bucket NO MESMO stack: assim o Terraform (e o Checkov)
#      enxergam a ligação "tfstate -> logs" por referência direta.
#
# Quem escreve aqui (cada um na sua "pasta", o prefixo):
#   cloudtrail/      -> CloudTrail: quem fez o quê na conta (global/audit)
#   vpc-flow-logs/   -> VPC Flow Logs: quem conversou com quem na rede (envs/dev)
#   s3-access/       -> S3 server access logs: cada acesso ao bucket de state
#
# Em empresa, este papel é de uma conta separada só para logs ("Log Archive",
# no padrão AWS Control Tower): nem o admin da conta de trabalho consegue
# apagar os logs. Aqui, com uma conta só, imitamos isso com a bucket policy
# (Deny de exclusão, item 7) e com o prevent_destroy.
# =============================================================================

locals {
  logs_bucket_name = "${var.project_name}-logs-${data.aws_caller_identity.current.account_id}"
  account_id       = data.aws_caller_identity.current.account_id

  # Nome da trilha do CloudTrail criada em global/audit. Precisa ser IGUAL
  # nos dois stacks: a bucket policy só aceita entregas DESTA trilha.
  # Mudou o nome lá? Mude aqui também (acoplamento documentado no README).
  trail_name = "${var.project_name}-trail"
  trail_arn  = "arn:aws:cloudtrail:${var.aws_region}:${local.account_id}:trail/${local.trail_name}"
}

# -----------------------------------------------------------------------------
# 1) O bucket de logs
# -----------------------------------------------------------------------------
resource "aws_s3_bucket" "logs" {
  #checkov:skip=CKV_AWS_18:Este E o bucket de logs; registrar acessos dele nele mesmo cria um laco infinito de logs. O acesso a ele fica no CloudTrail.
  #checkov:skip=CKV_AWS_144:Replicacao entre regioes dobraria o custo do lab. Em producao, replicar para a conta Log Archive.
  #checkov:skip=CKV_AWS_145:SSE-S3 escolhido por custo, mesma decisao do bucket de state (ADR).
  #checkov:skip=CKV2_AWS_62:Notificacoes de evento nao agregam aqui; alertas sobre os logs ficam para a integracao com o Wazuh.

  bucket = local.logs_bucket_name

  # Apagar o bucket de logs = apagar a trilha de auditoria. Trava igual à do
  # state (etapa 1).
  lifecycle {
    prevent_destroy = true
  }
}

# -----------------------------------------------------------------------------
# 2 e 3) Ownership e bloqueio de acesso público — iguais aos do state.
# count = 0 no emulador (o MiniStack não implementa); sempre criados na AWS.
# -----------------------------------------------------------------------------
resource "aws_s3_bucket_ownership_controls" "logs" {
  count  = var.use_local_emulator ? 0 : 1
  bucket = aws_s3_bucket.logs.id

  rule {
    # CloudTrail, Flow Logs e S3 access logs funcionam com ACLs desligadas,
    # desde que a permissão venha da bucket policy (item 7).
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_public_access_block" "logs" {
  count  = var.use_local_emulator ? 0 : 1
  bucket = aws_s3_bucket.logs.id

  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = true
  restrict_public_buckets = true
}

# -----------------------------------------------------------------------------
# 4) Versionamento: se alguém sobrescrever um arquivo de log, a versão
#    original continua guardada.
# -----------------------------------------------------------------------------
resource "aws_s3_bucket_versioning" "logs" {
  bucket = aws_s3_bucket.logs.id

  versioning_configuration {
    status = "Enabled"
  }
}

# -----------------------------------------------------------------------------
# 5) Criptografia em repouso (SSE-S3). Os três serviços que gravam aqui
#    aceitam SSE-S3 sem configuração extra.
# -----------------------------------------------------------------------------
resource "aws_s3_bucket_server_side_encryption_configuration" "logs" {
  bucket = aws_s3_bucket.logs.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# -----------------------------------------------------------------------------
# 6) Retenção: logs têm prazo. Guardar para sempre custa caro; apagar cedo
#    demais impede investigar um incidente descoberto meses depois.
#    (O tempo médio para detectar uma invasão costuma ser de MESES.)
# -----------------------------------------------------------------------------
resource "aws_s3_bucket_lifecycle_configuration" "logs" {
  bucket = aws_s3_bucket.logs.id

  rule {
    id     = "retencao-dos-logs"
    status = "Enabled"

    filter {}

    # Objetos ATUAIS expiram depois de N dias (padrão: 365).
    expiration {
      days = var.log_retention_days
    }

    # Versões antigas (sobrescritas ou "apagadas") somem depois de 30 dias.
    noncurrent_version_expiration {
      noncurrent_days = 30
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  depends_on = [aws_s3_bucket_versioning.logs]
}

# -----------------------------------------------------------------------------
# 7) BUCKET POLICY — quem pode gravar, e o que ninguém pode fazer
# -----------------------------------------------------------------------------
# Padrão de todas as permissões para serviços da AWS abaixo:
#   principal  = o SERVIÇO (ex.: cloudtrail.amazonaws.com), não uma pessoa;
#   aws:SourceAccount / aws:SourceArn = "só quando o serviço age em nome da
#     MINHA conta / do MEU recurso". Sem isso, outra conta poderia configurar
#     a própria trilha para gravar no seu bucket: é o ataque "confused
#     deputy" (o serviço confiável é usado como intermediário por terceiros).
data "aws_iam_policy_document" "logs" {
  # 7.1) Exigir HTTPS — igual ao bucket de state.
  statement {
    sid    = "NegarAcessoSemHTTPS"
    effect = "Deny"
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    actions = ["s3:*"]
    resources = [
      aws_s3_bucket.logs.arn,
      "${aws_s3_bucket.logs.arn}/*",
    ]
    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }

  # 7.2) Ninguém apaga log — nem você. Em incidente, a primeira coisa que um
  # invasor tenta é apagar rastros (MITRE ATT&CK T1070, Indicator Removal).
  # A expiração do item 6 continua funcionando: o lifecycle é executado pelo
  # próprio S3 e não passa por esta policy.
  statement {
    sid    = "NegarExclusaoDeLogs"
    effect = "Deny"
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    actions   = ["s3:DeleteObject", "s3:DeleteObjectVersion"]
    resources = ["${aws_s3_bucket.logs.arn}/*"]
  }

  # 7.3) S3 server access logs do bucket de state.
  statement {
    sid    = "S3AccessLogsDoState"
    effect = "Allow"
    principals {
      type        = "Service"
      identifiers = ["logging.s3.amazonaws.com"]
    }
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.logs.arn}/s3-access/*"]
    condition {
      test     = "ArnLike"
      variable = "aws:SourceArn"
      values   = [aws_s3_bucket.tfstate.arn]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }
  }

  # 7.4) CloudTrail: primeiro ele confere a ACL do bucket, depois grava.
  statement {
    sid    = "CloudTrailConfereBucket"
    effect = "Allow"
    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }
    actions   = ["s3:GetBucketAcl"]
    resources = [aws_s3_bucket.logs.arn]
    condition {
      test     = "StringEquals"
      variable = "aws:SourceArn"
      values   = [local.trail_arn]
    }
  }

  statement {
    sid    = "CloudTrailGrava"
    effect = "Allow"
    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }
    actions = ["s3:PutObject"]
    # O CloudTrail sempre grava em <prefixo>/AWSLogs/<id da conta>/...
    resources = ["${aws_s3_bucket.logs.arn}/cloudtrail/AWSLogs/${local.account_id}/*"]
    condition {
      test     = "StringEquals"
      variable = "s3:x-amz-acl"
      values   = ["bucket-owner-full-control"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceArn"
      values   = [local.trail_arn]
    }
  }

  # 7.5) VPC Flow Logs: o serviço que entrega é o "delivery.logs".
  statement {
    sid    = "FlowLogsConfereBucket"
    effect = "Allow"
    principals {
      type        = "Service"
      identifiers = ["delivery.logs.amazonaws.com"]
    }
    actions   = ["s3:GetBucketAcl", "s3:ListBucket"]
    resources = [aws_s3_bucket.logs.arn]
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }
    condition {
      test     = "ArnLike"
      variable = "aws:SourceArn"
      values   = ["arn:aws:logs:${var.aws_region}:${local.account_id}:*"]
    }
  }

  statement {
    sid    = "FlowLogsGrava"
    effect = "Allow"
    principals {
      type        = "Service"
      identifiers = ["delivery.logs.amazonaws.com"]
    }
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.logs.arn}/vpc-flow-logs/AWSLogs/${local.account_id}/*"]
    condition {
      test     = "StringEquals"
      variable = "s3:x-amz-acl"
      values   = ["bucket-owner-full-control"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }
    condition {
      test     = "ArnLike"
      variable = "aws:SourceArn"
      values   = ["arn:aws:logs:${var.aws_region}:${local.account_id}:*"]
    }
  }
}

resource "aws_s3_bucket_policy" "logs" {
  bucket = aws_s3_bucket.logs.id
  policy = data.aws_iam_policy_document.logs.json

  # Na AWS real, a policy só pode ser aplicada depois do bloqueio de acesso
  # público estar ativo (senão o S3 avalia a policy antes da proteção).
  depends_on = [aws_s3_bucket_public_access_block.logs]
}

# -----------------------------------------------------------------------------
# 8) S3 SERVER ACCESS LOGS do bucket de STATE (resolve o CKV_AWS_18)
# -----------------------------------------------------------------------------
# Cada leitura e gravação do state passa a ser registrada (quem, quando, de
# qual IP, qual arquivo). Responde à pergunta de incidente: "alguém baixou o
# state (o mapa da infraestrutura) fora do pipeline?".
# O CloudTrail com data events (global/audit) responde à mesma pergunta com
# mais detalhe (a identidade IAM). Os dois juntos = defesa em profundidade:
# se um falhar ou for desligado, o outro continua registrando.
resource "aws_s3_bucket_logging" "tfstate" {
  bucket        = aws_s3_bucket.tfstate.id
  target_bucket = aws_s3_bucket.logs.id
  target_prefix = "s3-access/tfstate/"

  # A permissão de gravação (item 7.3) precisa existir antes.
  depends_on = [aws_s3_bucket_policy.logs]
}
