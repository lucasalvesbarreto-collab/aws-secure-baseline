# =============================================================================
# modules/github-oidc/main.tf — o GitHub Actions entrando na AWS SEM senha
# =============================================================================
#
# O PROBLEMA: para o pipeline rodar "terraform apply", ele precisa de
# credenciais AWS. O jeito antigo era criar um usuário IAM, gerar uma access
# key e guardá-la nos Secrets do GitHub. Riscos:
#   - a chave NÃO expira: se vazar (log, fork, dependência maliciosa), vale
#     até alguém perceber e revogar;
#   - alguém precisa lembrar de rotacioná-la;
#   - ela funciona de QUALQUER lugar, não só do seu pipeline.
#
# A SOLUÇÃO (OIDC = OpenID Connect): federação de identidade.
#   1. Cada execução do GitHub Actions recebe do GitHub um TOKEN assinado
#      (um JWT) dizendo: "sou o repo X, branch Y, evento Z".
#   2. O pipeline apresenta esse token à AWS (sts:AssumeRoleWithWebIdentity).
#   3. A AWS confere a assinatura com o provedor OIDC cadastrado (item 1) e
#      as condições da TRUST POLICY da role (itens 2 e 3).
#   4. Se tudo bater, a AWS devolve credenciais TEMPORÁRIAS (até 1 hora).
# Nenhum segredo fica guardado em lugar nenhum. Nada para vazar ou rotacionar.
#
# DUAS ROLES (separação de funções / "segregation of duties"):
#   - PLAN  (somente leitura): usada em pull requests. Código não revisado
#     roda aqui, então ela NÃO pode alterar nada.
#   - APPLY (escrita): só pode ser assumida por jobs do Environment "dev" do
#     GitHub, que na etapa 4 vai exigir APROVAÇÃO humana.
#
# O QUE NENHUMA DAS DUAS PODE FAZER: mexer em IAM. Se a role do pipeline
# pudesse criar ou alterar políticas, ela poderia dar mais poder a si mesma
# (escalada de privilégio). Por isso este módulo é aplicado por um HUMANO
# (você), fora do pipeline, com um state separado (global/identity).
# =============================================================================

locals {
  # Endereço do emissor dos tokens do GitHub Actions. Ele aparece em 3 lugares:
  # na URL do provedor, e como prefixo das chaves de condição (:aud e :sub).
  oidc_host = "token.actions.githubusercontent.com"

  repo_full = "${var.github_owner}/${var.github_repo}"
}

# -----------------------------------------------------------------------------
# 1) PROVEDOR OIDC — "a AWS passa a confiar nos tokens assinados pelo GitHub"
# -----------------------------------------------------------------------------
# Existe UM por conta AWS para cada emissor. Sozinho ele não dá acesso a
# nada: só permite que roles (itens 4 e 5) aceitem tokens desse emissor.
resource "aws_iam_openid_connect_provider" "github" {
  url = "https://${local.oidc_host}"

  # "Audience" (aud): para quem o token foi emitido. A action oficial da AWS
  # (aws-actions/configure-aws-credentials) pede tokens com aud =
  # "sts.amazonaws.com". Um token emitido para outro serviço será recusado.
  client_id_list = ["sts.amazonaws.com"]

  # Observação: versões antigas exigiam "thumbprint_list" (o hash do
  # certificado TLS do GitHub). Hoje a AWS valida o GitHub pelas autoridades
  # certificadoras confiáveis e o campo é opcional no provider 6.

  tags = merge(var.tags, { Name = "${var.name_prefix}-github-oidc" })
}

# -----------------------------------------------------------------------------
# 2) TRUST POLICY da role de PLAN — QUEM pode assumir a role
# -----------------------------------------------------------------------------
# Toda role IAM tem dois tipos de política, e é essencial não confundir:
#   - TRUST policy (assume_role_policy): QUEM pode "vestir" a role.
#   - PERMISSION policy (itens 6 e 7): O QUE a role pode fazer depois.
data "aws_iam_policy_document" "trust_plan" {
  statement {
    sid     = "PermitirGitHubActionsPlan"
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    # "Federated" = a identidade vem de um provedor externo (o OIDC do item 1).
    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }

    # Condição 1: o token precisa ter sido emitido PARA a AWS (aud).
    condition {
      test     = "StringEquals"
      variable = "${local.oidc_host}:aud"
      values   = ["sts.amazonaws.com"]
    }

    # Condição 2: o "sub" (subject) do token diz DE ONDE ele veio.
    # Formatos que o GitHub usa:
    #   repo:DONO/REPO:pull_request           -> job disparado por pull request
    #   repo:DONO/REPO:ref:refs/heads/main    -> job na branch main
    #   repo:DONO/REPO:environment:NOME       -> job que usa um Environment
    # Vários valores numa mesma condição = "OU" (basta um bater).
    # Várias condições no mesmo statement = "E" (todas precisam bater).
    #
    # ERRO CLÁSSICO (já causou incidentes reais): usar StringLike com
    # curinga largo, como "repo:DONO/*" ou só "repo:*". Aí QUALQUER
    # repositório (às vezes de qualquer pessoa no GitHub!) assume a role.
    # Aqui usamos StringEquals, sem curinga: só ESTE repositório.
    condition {
      test     = "StringEquals"
      variable = "${local.oidc_host}:sub"
      values = [
        "repo:${local.repo_full}:pull_request",
        "repo:${local.repo_full}:ref:refs/heads/main",
      ]
    }
  }
}

# -----------------------------------------------------------------------------
# 3) TRUST POLICY da role de APPLY — só o Environment aprovado
# -----------------------------------------------------------------------------
# Quando um job do GitHub declara "environment: dev", o "sub" do token passa
# a ser "repo:DONO/REPO:environment:dev". Na etapa 4, esse Environment vai
# exigir aprovação manual. Resultado: nenhum código chega à AWS com permissão
# de escrita sem uma pessoa aprovar — nem um pull request, nem outra branch.
data "aws_iam_policy_document" "trust_apply" {
  statement {
    sid     = "PermitirGitHubActionsApplyNoEnvironment"
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_host}:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_host}:sub"
      values   = ["repo:${local.repo_full}:environment:${var.apply_environment}"]
    }
  }
}

# -----------------------------------------------------------------------------
# 4) e 5) AS ROLES
# -----------------------------------------------------------------------------
resource "aws_iam_role" "plan" {
  name                 = "${var.name_prefix}-github-plan"
  description          = "GitHub Actions: terraform plan (somente leitura) em PRs e na main"
  assume_role_policy   = data.aws_iam_policy_document.trust_plan.json
  max_session_duration = var.max_session_duration

  tags = merge(var.tags, { Name = "${var.name_prefix}-github-plan" })
}

resource "aws_iam_role" "apply" {
  name                 = "${var.name_prefix}-github-apply"
  description          = "GitHub Actions: terraform apply, somente no Environment aprovado"
  assume_role_policy   = data.aws_iam_policy_document.trust_apply.json
  max_session_duration = var.max_session_duration

  tags = merge(var.tags, { Name = "${var.name_prefix}-github-apply" })
}

# -----------------------------------------------------------------------------
# 6) PERMISSÕES da role de PLAN — ler, nunca alterar
# -----------------------------------------------------------------------------
data "aws_iam_policy_document" "plan_permissions" {
  #checkov:skip=CKV_AWS_356:O unico Resource "*" e o de ec2:Describe*, acoes de leitura que a AWS nao permite restringir por recurso.

  # Listar o bucket: o backend S3 precisa saber se o state existe.
  statement {
    sid       = "ListarBucketDoState"
    actions   = ["s3:ListBucket"]
    resources = [var.state_bucket_arn]
  }

  # Ler SOMENTE os states dos ambientes (envs/). O state de identidade
  # (global/) fica fora do alcance de pull requests, que rodam código
  # ainda não revisado. (Corrigido após revisão: antes era "/*".)
  statement {
    sid       = "LerState"
    actions   = ["s3:GetObject"]
    resources = ["${var.state_bucket_arn}/envs/*"]
  }

  # Detalhe que pouca gente percebe: até o "terraform plan" TRAVA o state
  # (cria e depois apaga o arquivo .tflock do use_lockfile). Sem esta
  # permissão o plan falharia. Mas repare: escrita SÓ em arquivos que
  # terminam em ".tflock" — a role continua sem poder alterar o state.
  statement {
    sid       = "TravarStateDuranteOPlan"
    actions   = ["s3:PutObject", "s3:DeleteObject"]
    resources = ["${var.state_bucket_arn}/envs/*.tflock"]
  }

  # Ler a infraestrutura de rede (o plan compara o state com a AWS real).
  # Describe* = todas as ações de leitura do EC2/VPC. Ler é seguro.
  statement {
    sid       = "LerRede"
    actions   = ["ec2:Describe*"]
    resources = ["*"] # ações Describe do EC2 não aceitam recursos específicos
  }
}

# -----------------------------------------------------------------------------
# 7) PERMISSÕES da role de APPLY — escrever só o necessário
# -----------------------------------------------------------------------------
data "aws_iam_policy_document" "apply_permissions" {
  #checkov:skip=CKV_AWS_356:Describe e Create de VPC nao aceitam ARN especifico antes de o recurso existir; controles compensatorios: lista fechada de acoes, trava de regiao e Deny explicito. Melhoria futura: ABAC por tag.

  statement {
    sid       = "ListarBucketDoState"
    actions   = ["s3:ListBucket"]
    resources = [var.state_bucket_arn]
  }

  # Ler e gravar state SOMENTE sob "envs/". O state de global/identity
  # (este módulo!) fica fora do alcance do pipeline: ele não consegue
  # nem ler nem adulterar o state que define as próprias permissões.
  statement {
    sid       = "LerEGravarStateDosAmbientes"
    actions   = ["s3:GetObject", "s3:PutObject"]
    resources = ["${var.state_bucket_arn}/envs/*"]
  }

  statement {
    sid       = "LiberarTravaDoState"
    actions   = ["s3:DeleteObject"]
    resources = ["${var.state_bucket_arn}/envs/*.tflock"]
  }

  statement {
    sid       = "LerRede"
    actions   = ["ec2:Describe*"]
    resources = ["*"]
  }

  # Exatamente as ações que o módulo de rede usa — nem "ec2:*", nem mais.
  # Ex.: a role NÃO pode criar máquinas (ec2:RunInstances), então mesmo
  # com o pipeline comprometido ninguém sobe mineradores de criptomoeda.
  statement {
    sid = "GerenciarRede"
    actions = [
      "ec2:CreateVpc", "ec2:DeleteVpc", "ec2:ModifyVpcAttribute",
      "ec2:CreateSubnet", "ec2:DeleteSubnet", "ec2:ModifySubnetAttribute",
      "ec2:CreateInternetGateway", "ec2:DeleteInternetGateway",
      "ec2:AttachInternetGateway", "ec2:DetachInternetGateway",
      "ec2:CreateRouteTable", "ec2:DeleteRouteTable",
      "ec2:CreateRoute", "ec2:DeleteRoute", "ec2:ReplaceRoute",
      "ec2:AssociateRouteTable", "ec2:DisassociateRouteTable",
      "ec2:CreateSecurityGroup", "ec2:DeleteSecurityGroup",
      "ec2:AuthorizeSecurityGroupIngress", "ec2:AuthorizeSecurityGroupEgress",
      "ec2:RevokeSecurityGroupIngress", "ec2:RevokeSecurityGroupEgress",
      "ec2:ModifySecurityGroupRules",
      "ec2:UpdateSecurityGroupRuleDescriptionsIngress",
      "ec2:UpdateSecurityGroupRuleDescriptionsEgress",
      "ec2:CreateVpcEndpoint", "ec2:DeleteVpcEndpoints", "ec2:ModifyVpcEndpoint",
      "ec2:CreateTags", "ec2:DeleteTags",
      # Etapa 5: VPC Flow Logs com destino S3. O logs:*LogDelivery é exigido
      # pela AWS de quem cria um flow log que entrega em S3.
      "ec2:CreateFlowLogs", "ec2:DeleteFlowLogs",
      "logs:CreateLogDelivery", "logs:DeleteLogDelivery",
    ]
    resources = ["*"]

    # aws:RequestedRegion: a região para onde a chamada foi feita.
    # Mesmo com a credencial roubada, não dá para criar nada em outra região
    # (atacantes adoram regiões que ninguém monitora).
    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = [var.allowed_region]
    }
  }

  # DENY explícito: no IAM, um Deny SEMPRE vence qualquer Allow, mesmo que
  # alguém anexe por engano uma política ampla a esta role no futuro.
  # É a camada que o prevent_destroy (etapa 1) não oferecia.
  statement {
    sid    = "ProtegerBucketDoState"
    effect = "Deny"
    actions = [
      "s3:DeleteBucket",              # apagar o bucket
      "s3:DeleteBucketPolicy",        # remover a exigência de HTTPS
      "s3:PutBucketPolicy",           # trocar a policy por uma permissiva
      "s3:PutBucketVersioning",       # desligar o versionamento
      "s3:PutLifecycleConfiguration", # apagar versões antigas mais cedo
      "s3:DeleteObjectVersion",       # destruir o histórico do state
      "s3:PutBucketLogging",          # desligar o registro de acessos ao state (etapa 5)
    ]
    resources = [
      var.state_bucket_arn,
      "${var.state_bucket_arn}/*",
    ]
  }

  # Etapa 5: o pipeline NUNCA mexe na própria vigilância.
  # Desligar ou apagar logs é a técnica MITRE ATT&CK T1562.008
  # (Impair Defenses: Disable or Modify Cloud Logs). Mesmo com a credencial
  # do pipeline roubada, a trilha e o bucket de logs continuam intactos.
  statement {
    sid    = "ProtegerTrilhaDeAuditoria"
    effect = "Deny"
    actions = [
      "cloudtrail:*", # StopLogging, DeleteTrail, PutEventSelectors...
    ]
    resources = ["*"]
  }

  statement {
    sid    = "ProtegerBucketDeLogs"
    effect = "Deny"
    actions = [
      "s3:DeleteBucket",
      "s3:DeleteBucketPolicy",
      "s3:PutBucketPolicy",
      "s3:PutBucketVersioning",
      "s3:PutLifecycleConfiguration",
      "s3:DeleteObject",
      "s3:DeleteObjectVersion",
      "s3:PutObject", # só os serviços da AWS gravam logs, nunca o pipeline
    ]
    resources = [
      var.logs_bucket_arn,
      "${var.logs_bucket_arn}/*",
    ]
  }

  # Nenhuma ação de IAM: impede a escalada de privilégio descrita no topo.
  statement {
    sid       = "NegarQualquerAcaoDeIAM"
    effect    = "Deny"
    actions   = ["iam:*"]
    resources = ["*"]
  }
}

# -----------------------------------------------------------------------------
# 8) Transformar os documentos em POLÍTICAS GERENCIADAS e anexar às roles
# -----------------------------------------------------------------------------
# aws_iam_policy (gerenciada) x política "inline" (dentro da role):
# a gerenciada tem ARN próprio, histórico de versões na AWS e aparece
# separada nas auditorias — mais fácil de revisar e reaproveitar.
resource "aws_iam_policy" "plan" {
  name        = "${var.name_prefix}-github-plan"
  description = "Somente leitura: state e rede, mais a trava do state"
  policy      = data.aws_iam_policy_document.plan_permissions.json

  tags = merge(var.tags, { Name = "${var.name_prefix}-github-plan" })
}

resource "aws_iam_policy" "apply" {
  name        = "${var.name_prefix}-github-apply"
  description = "Escrita minima: state dos ambientes e recursos de rede"
  policy      = data.aws_iam_policy_document.apply_permissions.json

  tags = merge(var.tags, { Name = "${var.name_prefix}-github-apply" })
}

resource "aws_iam_role_policy_attachment" "plan" {
  role       = aws_iam_role.plan.name
  policy_arn = aws_iam_policy.plan.arn
}

resource "aws_iam_role_policy_attachment" "apply" {
  role       = aws_iam_role.apply.name
  policy_arn = aws_iam_policy.apply.arn
}
