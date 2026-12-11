# =============================================================================
# envs/dev/main.tf — o ambiente dev CHAMA o módulo de rede
# =============================================================================
# Bloco module: "use o código daquela pasta, com estes valores".
#   source -> onde está o módulo. Aqui, um caminho LOCAL relativo
#             (../../ = sobe duas pastas: de envs/dev para a raiz do projeto).
#             Em empresa, costuma ser um repositório Git com versão fixa, ex.:
#             source = "git::https://github.com/org/modulos.git//network?ref=v1.2.0"
#   demais linhas -> os valores das variables do módulo.
#
# Sempre que mudar o "source" ou criar um módulo novo, rode "terraform init"
# de novo: é ele que "instala" os módulos (copia/linka para .terraform/modules).

# Quem sou eu? Para calcular o nome do bucket de logs (mesma convenção do
# bootstrap: <projeto>-logs-<id da conta>), sem copiar e colar entre pastas.
data "aws_caller_identity" "current" {}

locals {
  logs_bucket_arn = "arn:aws:s3:::${var.project_name}-logs-${data.aws_caller_identity.current.account_id}"
}

module "network" {
  source = "../../modules/network"

  name                       = "${var.project_name}-${var.environment}"
  vpc_cidr                   = var.vpc_cidr
  azs                        = var.azs
  enable_s3_gateway_endpoint = var.enable_s3_gateway_endpoint
  flow_logs_bucket_arn       = local.logs_bucket_arn # etapa 5
}
