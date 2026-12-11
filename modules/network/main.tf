# =============================================================================
# modules/network/main.tf — a rede (VPC) do projeto
# =============================================================================
# Desenho da rede (VPC 10.0.0.0/16, 2 AZs):
#
#                         Internet
#                            |
#                   [ Internet Gateway ]
#                            |
#        +-------------------+-------------------+
#        |  rota 0.0.0.0/0 -> IGW (tabela pública)|
#   [pública us-east-1a]               [pública us-east-1b]
#      10.0.0.0/24                         10.0.1.0/24
#
#   [privada us-east-1a]               [privada us-east-1b]
#      10.0.10.0/24                        10.0.11.0/24
#        |  tabela privada: SEM rota para a internet  |
#        +------------[ Gateway Endpoint S3 ]---------+
#
# Decisão de custo/segurança: NÃO há NAT Gateway (~US$ 30+/mês, mesmo parado).
# As sub-redes privadas ficam ISOLADAS da internet (nem entrada, nem saída).
# Para acessar o S3, usam o Gateway Endpoint, que é GRATUITO e mantém o
# tráfego dentro da rede da AWS. Menos caminhos para a internet = menor
# superfície de ataque e menos risco de exfiltração de dados.
# =============================================================================

# -----------------------------------------------------------------------------
# Região atual: lida do provider (quem chama o módulo decide a região).
# No provider AWS 6, o atributo se chama "region" (o antigo "name" está obsoleto).
# -----------------------------------------------------------------------------
data "aws_region" "current" {}

# -----------------------------------------------------------------------------
# LOCALS: cálculo automático das sub-redes
# -----------------------------------------------------------------------------
locals {
  # EXPRESSÃO FOR: monta um mapa a partir de uma lista.
  #   for index, az in var.azs : az => valor
  #   - percorre a lista var.azs; "index" é a posição (0, 1, ...) e "az" o item
  #   - para cada item, cria a entrada  chave => valor  do mapa
  #
  # cidrsubnet(faixa, bits_extras, número) recorta uma sub-rede de uma faixa:
  #   cidrsubnet("10.0.0.0/16", 8, 0)  -> "10.0.0.0/24"   (16 + 8 = /24)
  #   cidrsubnet("10.0.0.0/16", 8, 1)  -> "10.0.1.0/24"
  #   cidrsubnet("10.0.0.0/16", 8, 10) -> "10.0.10.0/24"
  #
  # Resultado com as AZs padrão:
  #   public_subnets  = { "us-east-1a" = "10.0.0.0/24",  "us-east-1b" = "10.0.1.0/24" }
  #   private_subnets = { "us-east-1a" = "10.0.10.0/24", "us-east-1b" = "10.0.11.0/24" }
  # O "+ 10" separa as faixas: públicas começam em .0, privadas em .10 —
  # fica fácil reconhecer o tipo da sub-rede só de olhar o IP.
  public_subnets  = { for index, az in var.azs : az => cidrsubnet(var.vpc_cidr, 8, index) }
  private_subnets = { for index, az in var.azs : az => cidrsubnet(var.vpc_cidr, 8, index + 10) }
}

# -----------------------------------------------------------------------------
# 1) A VPC — a sua rede privada isolada dentro da AWS
# -----------------------------------------------------------------------------
# Nome local "this": convenção para módulos que criam UM recurso principal
# daquele tipo (lê-se "a VPC deste módulo").
resource "aws_vpc" "this" {
  cidr_block = var.vpc_cidr

  # Liga o DNS interno da AWS. Necessário para os VPC endpoints funcionarem
  # e para os recursos terem nomes resolvíveis dentro da VPC.
  enable_dns_support   = true
  enable_dns_hostnames = true

  # merge() junta mapas: as tags extras do usuário + a tag Name deste recurso.
  tags = merge(var.tags, { Name = "${var.name}-vpc" })
}

# -----------------------------------------------------------------------------
# 2) "Desarmar" o security group padrão
# -----------------------------------------------------------------------------
# Toda VPC nasce com um security group "default" que permite todo tráfego
# entre os recursos que o usam e toda saída. Se alguém criar uma máquina e
# esquecer de escolher um SG, ela cai nesse — permissivo demais.
# Este recurso é especial: ele NÃO cria um SG, ele ADOTA o default existente.
# Como não declaramos nenhum bloco ingress/egress, o Terraform REMOVE todas
# as regras. Resultado: o SG default não deixa passar nada.
# (Recomendação do CIS AWS Foundations Benchmark; o Checkov verifica isso.)
resource "aws_default_security_group" "this" {
  vpc_id = aws_vpc.this.id

  tags = merge(var.tags, { Name = "${var.name}-default-sg-nao-usar" })
}

# -----------------------------------------------------------------------------
# 3) Internet Gateway — a "porta" da VPC para a internet
# -----------------------------------------------------------------------------
# Sozinho ele não expõe nada: só as sub-redes cuja tabela de rotas apontar
# para ele (as públicas) ganham caminho para a internet.
resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id

  tags = merge(var.tags, { Name = "${var.name}-igw" })
}

# -----------------------------------------------------------------------------
# 4) Sub-redes PÚBLICAS — uma por AZ
# -----------------------------------------------------------------------------
# for_each x count (os dois criam várias cópias de um recurso):
#   count    -> cópias numeradas: public[0], public[1]
#   for_each -> cópias com NOME:  public["us-east-1a"], public["us-east-1b"]
# Com count, se você remover a primeira AZ da lista, a [1] vira [0] e o
# Terraform DESTRÓI e RECRIA sub-redes que nem mudaram. Com for_each, cada
# sub-rede é identificada pela AZ, e remover uma não afeta as outras.
# Regra prática: use for_each sempre que os itens tiverem uma identidade.
resource "aws_subnet" "public" {
  for_each = local.public_subnets

  vpc_id            = aws_vpc.this.id
  availability_zone = each.key   # each.key   = a chave do mapa (a AZ)
  cidr_block        = each.value # each.value = o valor do mapa (o CIDR)

  # false = máquinas criadas aqui NÃO recebem IP público automaticamente.
  # IP público passa a ser uma decisão explícita, recurso por recurso,
  # em vez de um efeito colateral. (Checkov: CKV_AWS_130)
  map_public_ip_on_launch = false

  tags = merge(var.tags, {
    Name = "${var.name}-public-${each.key}"
    Tier = "public" # facilita filtrar sub-redes por tipo (ex.: em outros módulos)
  })
}

# -----------------------------------------------------------------------------
# 5) Sub-redes PRIVADAS — uma por AZ
# -----------------------------------------------------------------------------
resource "aws_subnet" "private" {
  for_each = local.private_subnets

  vpc_id                  = aws_vpc.this.id
  availability_zone       = each.key
  cidr_block              = each.value
  map_public_ip_on_launch = false

  tags = merge(var.tags, {
    Name = "${var.name}-private-${each.key}"
    Tier = "private"
  })
}

# -----------------------------------------------------------------------------
# 6) Tabela de rotas PÚBLICA + rota para a internet
# -----------------------------------------------------------------------------
# Tabela de rotas = "placa de trânsito" da sub-rede: diz para onde mandar
# cada destino. O que torna uma sub-rede "pública" é ESTA rota, e não o nome.
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id

  tags = merge(var.tags, { Name = "${var.name}-rt-public" })
}

# Rota separada em recurso próprio (em vez de bloco "route" dentro da tabela):
# fica mais claro no plano o que mudou e evita conflitos se outros módulos
# adicionarem rotas à mesma tabela no futuro.
resource "aws_route" "public_internet" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0" # "qualquer destino" que não seja a própria VPC
  gateway_id             = aws_internet_gateway.this.id
}

# Associa cada sub-rede pública à tabela pública.
# for_each sobre aws_subnet.public: percorre as sub-redes criadas acima.
# Aqui each.value é o OBJETO sub-rede inteiro, por isso each.value.id.
resource "aws_route_table_association" "public" {
  for_each = aws_subnet.public

  subnet_id      = each.value.id
  route_table_id = aws_route_table.public.id
}

# -----------------------------------------------------------------------------
# 7) Tabela de rotas PRIVADA — sem rota para a internet
# -----------------------------------------------------------------------------
# Nenhum recurso aws_route aponta para esta tabela: ela só conhece a rota
# "local" (a própria VPC), que a AWS cria automaticamente.
# Sem NAT Gateway, um servidor comprometido aqui não consegue baixar
# ferramentas da internet nem enviar dados para fora (exfiltração).
resource "aws_route_table" "private" {
  vpc_id = aws_vpc.this.id

  tags = merge(var.tags, { Name = "${var.name}-rt-private" })
}

resource "aws_route_table_association" "private" {
  for_each = aws_subnet.private

  subnet_id      = each.value.id
  route_table_id = aws_route_table.private.id
}

# -----------------------------------------------------------------------------
# 8) VPC Gateway Endpoint para o S3 (opcional, gratuito)
# -----------------------------------------------------------------------------
# Adiciona à tabela privada uma rota especial para o S3 que passa pela rede
# interna da AWS. É a alternativa barata e segura ao NAT Gateway para o caso
# mais comum: servidores privados que precisam ler/gravar no S3.
# count = 1 cria, count = 0 não cria (controle pela variável).
resource "aws_vpc_endpoint" "s3" {
  count = var.enable_s3_gateway_endpoint ? 1 : 0

  vpc_id            = aws_vpc.this.id
  service_name      = "com.amazonaws.${data.aws_region.current.region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [aws_route_table.private.id]

  tags = merge(var.tags, { Name = "${var.name}-vpce-s3" })
}

# -----------------------------------------------------------------------------
# 9) Security group da aplicação — exemplo de menor privilégio
# -----------------------------------------------------------------------------
# Security group = firewall "stateful" ligado a cada recurso (máquina, banco...).
# Stateful: se a entrada é permitida, a resposta volta automaticamente.
#
# Ao criar um SG, a AWS adiciona sozinha uma regra de SAÍDA "libera tudo".
# O Terraform REMOVE essa regra automática; só existem as que declararmos.
resource "aws_security_group" "app" {
  #checkov:skip=CKV2_AWS_5:SG criado de proposito para as cargas de trabalho das proximas etapas; ainda nao ha recurso para anexar.

  name        = "${var.name}-app-sg"
  description = "Aplicacao interna: HTTPS apenas dentro da VPC"
  vpc_id      = aws_vpc.this.id

  tags = merge(var.tags, { Name = "${var.name}-app-sg" })
}

# Regras em recursos separados (aws_vpc_security_group_*_rule): é a forma
# recomendada no provider atual. Cada regra tem ID próprio, descrição própria
# e aparece separada no plano — mais fácil de revisar e auditar.
# A descrição em cada regra é exigida por boas práticas (Checkov: CKV_AWS_23):
# daqui a 6 meses, ninguém lembra por que a porta X foi aberta.
resource "aws_vpc_security_group_ingress_rule" "app_https_from_vpc" {
  security_group_id = aws_security_group.app.id
  description       = "HTTPS vindo somente de dentro da VPC"
  cidr_ipv4         = var.vpc_cidr # origem: só IPs da própria VPC, nunca 0.0.0.0/0
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
}

resource "aws_vpc_security_group_egress_rule" "app_https_to_vpc" {
  security_group_id = aws_security_group.app.id
  description       = "HTTPS para servicos dentro da VPC"
  cidr_ipv4         = var.vpc_cidr
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
}

# -----------------------------------------------------------------------------
# 10) VPC FLOW LOGS — o "registro de chamadas" da rede (etapa 5)
# -----------------------------------------------------------------------------
# Cada conexão que passa pelas interfaces de rede da VPC vira uma linha:
#   origem, destino, porta, protocolo, bytes e ACCEPT/REJECT.
# Para que serve na prática (SOC / resposta a incidente):
#   - Detectar varredura de portas: muitos REJECT da mesma origem.
#   - Detectar exfiltração: volume de bytes anormal saindo para um IP externo
#     (MITRE ATT&CK T1048, Exfiltration Over Alternative Protocol).
#   - Provar o que NÃO aconteceu: "esse IP nunca falou com o banco".
# Os Flow Logs NÃO guardam o conteúdo dos pacotes, só os metadados.
resource "aws_flow_log" "this" {
  vpc_id = aws_vpc.this.id

  # ALL = aceitos e rejeitados. Só REJECT economiza espaço, mas esconde a
  # exfiltração (que é tráfego ACEITO). Para segurança, ALL.
  traffic_type = "ALL"

  # Destino S3 (e não CloudWatch Logs): bem mais barato para guardar por
  # meses, e pronto para consultar com Athena ou ingerir no Wazuh.
  log_destination_type = "s3"
  log_destination      = "${var.flow_logs_bucket_arn}/vpc-flow-logs/"

  # A cada 10 min (600 s) os registros são agregados e entregues.
  # 60 s dá mais precisão de tempo, com mais arquivos (custo de requisições).
  max_aggregation_interval = 600

  # Declarado explicitamente para o plan seguinte não acusar diferença:
  # a AWS sempre devolve estas opções na leitura (idempotência).
  destination_options {
    file_format                = "plain-text"
    hive_compatible_partitions = false
    per_hour_partition         = true # um "diretório" por hora: consultas mais baratas
  }

  tags = merge(var.tags, { Name = "${var.name}-flow-logs" })
}
