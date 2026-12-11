# =============================================================================
# modules/network/outputs.tf — o que o módulo devolve para quem o chamou
# =============================================================================
# Fora do módulo, só é possível acessar o que estiver aqui.
# Isso é ENCAPSULAMENTO: o módulo esconde os detalhes internos e expõe só
# uma "interface" estável. Outros módulos (ex.: um servidor na etapa futura)
# vão usar estes valores: module.network.private_subnet_ids, etc.

output "vpc_id" {
  description = "ID da VPC."
  value       = aws_vpc.this.id
}

output "vpc_cidr" {
  description = "Faixa de IPs da VPC."
  value       = aws_vpc.this.cidr_block
}

# Expressão for transformando o mapa de OBJETOS sub-rede em um mapa simples
# AZ => ID. Ex.: { "us-east-1a" = "subnet-0abc...", "us-east-1b" = "subnet-0def..." }
output "public_subnet_ids" {
  description = "IDs das sub-redes públicas, por AZ."
  value       = { for az, subnet in aws_subnet.public : az => subnet.id }
}

output "private_subnet_ids" {
  description = "IDs das sub-redes privadas, por AZ."
  value       = { for az, subnet in aws_subnet.private : az => subnet.id }
}

output "app_security_group_id" {
  description = "ID do security group da aplicação (HTTPS apenas dentro da VPC)."
  value       = aws_security_group.app.id
}

# try() devolve o primeiro valor que não der erro. Se o endpoint não foi
# criado (count = 0), aws_vpc_endpoint.s3[0] não existe e daria erro;
# nesse caso o output fica null.
output "s3_endpoint_id" {
  description = "ID do VPC Gateway Endpoint do S3 (null se desabilitado)."
  value       = try(aws_vpc_endpoint.s3[0].id, null)
}

output "flow_log_id" {
  description = "ID do VPC Flow Log (para conferir com: aws ec2 describe-flow-logs)."
  value       = aws_flow_log.this.id
}
