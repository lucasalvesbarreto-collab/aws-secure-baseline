# =============================================================================
# main.tf — o bucket S3 que vai guardar o state de TODO o projeto
# =============================================================================
# O "problema do ovo e da galinha":
#   O Terraform precisa de um bucket para guardar o state... mas quem cria o
#   bucket? O próprio Terraform. Por isso esta pasta "bootstrap" existe: ela
#   roda UMA vez, com state local, só para criar o bucket. Todo o resto do
#   projeto (rede, IAM, logs) vai guardar o state dentro deste bucket.
#
# Por que o state precisa de tanta proteção?
#   1. Ele pode conter segredos em texto puro.
#   2. Ele é o "mapa" da sua infraestrutura (útil para um atacante).
#   3. Se ele for apagado ou corrompido, o Terraform "esquece" o que criou.
# Cada recurso abaixo resolve um desses riscos.
# =============================================================================

# -----------------------------------------------------------------------------
# DATA SOURCE: lê informações que já existem (não cria nada).
# Aqui perguntamos à AWS: "com qual conta eu estou autenticado?"
# É o equivalente ao comando "aws sts get-caller-identity".
# -----------------------------------------------------------------------------
data "aws_caller_identity" "current" {}

# -----------------------------------------------------------------------------
# LOCALS: "variáveis internas", calculadas a partir de outras informações.
# Diferença para variable: o usuário não consegue alterar um local.
# -----------------------------------------------------------------------------
locals {
  # Nomes de bucket S3 são GLOBAIS: nenhuma pessoa no mundo pode ter um bucket
  # com o mesmo nome. Colocar o ID da sua conta (12 dígitos) no final garante
  # que o nome seja único, sem você precisar inventar sufixos aleatórios.
  # A sintaxe "${...}" insere o valor de uma expressão dentro do texto.
  bucket_name = "${var.project_name}-tfstate-${data.aws_caller_identity.current.account_id}"
}

# -----------------------------------------------------------------------------
# 1) O BUCKET em si
# Sintaxe: resource "<TIPO>" "<NOME_LOCAL>" { ... }
#   TIPO       -> o que criar na AWS (definido pelo provider)
#   NOME_LOCAL -> como VOCÊ se refere a ele no código (aws_s3_bucket.tfstate)
# -----------------------------------------------------------------------------
resource "aws_s3_bucket" "tfstate" {
  # ---------------------------------------------------------------------------
  # EXCEÇÕES DO CHECKOV (riscos aceitos, com justificativa)
  # Formato das linhas abaixo: a palavra checkov, dois-pontos, skip, igual,
  # o ID da regra, dois-pontos e a justificativa. (Não escrevemos o formato
  # literal aqui porque o Checkov tentaria ler ESTE comentário como um skip.)
  # O Checkov pula a verificação e MOSTRA o skip no relatório, com o motivo.
  # Regra do projeto: nunca pular sem justificativa; cada skip é uma decisão
  # revisável no pull request, e não um alerta silenciado.
  # ---------------------------------------------------------------------------
  #checkov:skip=CKV_AWS_144:Replicacao entre regioes dobraria o custo; o versionamento ja permite recuperar o state. Em producao, habilitar.
  #checkov:skip=CKV_AWS_145:SSE-S3 (AES256) escolhido por custo; KMS daria controle de uso da chave. Decisao registrada em ADR.
  #checkov:skip=CKV2_AWS_62:Notificacoes de evento nao agregam ao bucket de state; a auditoria de acesso vem do CloudTrail (etapa 5).

  bucket = local.bucket_name

  # lifecycle é um bloco do Terraform (não da AWS): muda o comportamento do
  # próprio Terraform com este recurso.
  lifecycle {
    # prevent_destroy = true faz qualquer "terraform destroy" ou mudança que
    # recrie o bucket FALHAR com erro. É uma trava contra o erro humano mais
    # caro deste projeto: apagar o lugar onde está o state de tudo.
    # Para apagar de propósito, você precisa editar esta linha antes — uma
    # decisão consciente, que fica registrada no histórico do Git.
    prevent_destroy = true
  }
}

# -----------------------------------------------------------------------------
# 2) DONO DOS OBJETOS: desliga ACLs (o modelo de permissão antigo do S3)
# -----------------------------------------------------------------------------
# Com "BucketOwnerEnforced", todo arquivo pertence à conta dona do bucket e as
# permissões passam a ser controladas SÓ por políticas IAM e pela bucket policy.
# Menos mecanismos de permissão = menos lugares para errar. É a recomendação
# atual da própria AWS.
#
# ATENÇÃO (modo emulador): a documentação do MiniStack não lista suporte a
# "ownership controls" nem a "public access block" (item 3). Para o apply não
# quebrar no emulador, estes dois recursos usam "count":
#   count = 0 -> o recurso NÃO é criado
#   count = 1 -> o recurso é criado normalmente
# Na AWS real (use_local_emulator = false) eles SEMPRE são criados.
# Fica registrado como limitação do laboratório no README — transparência.
resource "aws_s3_bucket_ownership_controls" "tfstate" {
  count = var.use_local_emulator ? 0 : 1

  # Referência a outro recurso: <TIPO>.<NOME_LOCAL>.<ATRIBUTO>
  # Isso também cria uma DEPENDÊNCIA: o Terraform sabe que precisa criar o
  # bucket antes deste recurso (ele monta um grafo de dependências sozinho).
  bucket = aws_s3_bucket.tfstate.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

# -----------------------------------------------------------------------------
# 3) BLOQUEIO DE ACESSO PÚBLICO — os 4 "interruptores" de segurança do S3
# -----------------------------------------------------------------------------
# Bucket público por engano é uma das causas mais comuns de vazamento de dados
# em cloud. Estas 4 opções garantem que, mesmo se alguém tentar depois, o
# bucket não fique público.
resource "aws_s3_bucket_public_access_block" "tfstate" {
  count = var.use_local_emulator ? 0 : 1 # ver explicação no item 2

  bucket = aws_s3_bucket.tfstate.id

  block_public_acls       = true # recusa novas ACLs públicas
  ignore_public_acls      = true # ignora ACLs públicas que já existam
  block_public_policy     = true # recusa bucket policy que torne o bucket público
  restrict_public_buckets = true # se mesmo assim houver policy pública, restringe o acesso
}

# -----------------------------------------------------------------------------
# 4) VERSIONAMENTO — o "Ctrl+Z" do state
# -----------------------------------------------------------------------------
# Toda vez que o Terraform grava o state, o S3 guarda a versão anterior em vez
# de sobrescrever. Se o state corromper (ou alguém apagar o arquivo), você
# restaura uma versão anterior. A documentação do Terraform recomenda isso
# fortemente para o backend S3.
resource "aws_s3_bucket_versioning" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  versioning_configuration {
    status = "Enabled"
  }
}

# -----------------------------------------------------------------------------
# 5) CRIPTOGRAFIA EM REPOUSO (at rest)
# -----------------------------------------------------------------------------
# Todo arquivo gravado no bucket é criptografado no disco da AWS.
# "AES256" = SSE-S3: a AWS gerencia a chave. Não tem custo.
# Alternativa: "aws:kms" com uma chave KMS própria (~US$ 1/mês por chave +
# cobrança por requisição). O ganho do KMS é controlar QUEM pode usar a chave
# e ter cada uso registrado no CloudTrail. Para o lab, SSE-S3 é suficiente —
# isso é uma "decisão de risco" para documentar no README (custo x controle).
resource "aws_s3_bucket_server_side_encryption_configuration" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# -----------------------------------------------------------------------------
# 6) CICLO DE VIDA — limpeza automática de versões antigas
# -----------------------------------------------------------------------------
# Sem isto, o versionamento guarda TODAS as versões para sempre e o bucket
# cresce sem parar (custo). Aqui definimos regras de faxina.
resource "aws_s3_bucket_lifecycle_configuration" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id

  rule {
    id     = "expirar-versoes-antigas-do-state"
    status = "Enabled"

    # filter vazio = a regra vale para TODOS os objetos do bucket.
    filter {}

    # Versões "não atuais" (as antigas, guardadas pelo versionamento) são
    # apagadas depois de N dias. A versão ATUAL nunca é afetada.
    noncurrent_version_expiration {
      noncurrent_days = var.noncurrent_version_retention_days
    }

    # Uploads grandes são enviados em partes (multipart). Se um upload falhar
    # no meio, as partes ficam "perdidas" ocupando espaço (e sendo cobradas).
    # Esta linha apaga essas sobras depois de 7 dias.
    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  # depends_on força uma ordem que o Terraform não consegue deduzir sozinho:
  # regras de "versões não atuais" só fazem sentido com o versionamento ativo.
  depends_on = [aws_s3_bucket_versioning.tfstate]
}

# -----------------------------------------------------------------------------
# 7) BUCKET POLICY — exigir HTTPS (criptografia em trânsito)
# -----------------------------------------------------------------------------
# Primeiro montamos o JSON da policy com um data source. Vantagem em relação a
# escrever o JSON na mão: o Terraform valida a sintaxe e evita erro de vírgula.
data "aws_iam_policy_document" "tfstate" {
  statement {
    sid    = "NegarAcessoSemHTTPS" # identificador da regra (só letras e números)
    effect = "Deny"                # NEGAR. No IAM, um Deny explícito sempre vence um Allow.

    # Vale para QUALQUER pessoa ou serviço, inclusive você mesmo.
    principals {
      type        = "*"
      identifiers = ["*"]
    }

    # Todas as ações do S3 (ler, gravar, apagar...).
    actions = ["s3:*"]

    # Vale para o bucket (ARN do bucket) E para todos os arquivos dentro dele
    # (ARN + "/*"). São dois recursos diferentes para o IAM.
    resources = [
      aws_s3_bucket.tfstate.arn,
      "${aws_s3_bucket.tfstate.arn}/*",
    ]

    # A condição que ativa o Deny: a requisição NÃO veio por HTTPS.
    # "aws:SecureTransport" é uma chave que a AWS preenche em toda requisição.
    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

# Agora aplicamos o JSON gerado acima ao bucket.
resource "aws_s3_bucket_policy" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id
  policy = data.aws_iam_policy_document.tfstate.json

  # O bloqueio de acesso público precisa existir antes da policy, para que a
  # AWS avalie a policy já com as proteções ligadas (evita erros de ordem).
  # Funciona mesmo quando o recurso tem count = 0 (aí a dependência é ignorada).
  depends_on = [aws_s3_bucket_public_access_block.tfstate]
}
