# TESTE NEGATIVO — este arquivo existe só para provar que o Checkov barra
# código inseguro. Será removido no commit seguinte. NÃO aplicar.
resource "aws_security_group" "teste_inseguro" {
  name        = "teste-inseguro"
  description = "Teste negativo: deve ser barrado pelo Checkov"
  vpc_id      = module.network.vpc_id

  ingress {
    description = "SSH aberto para a internet"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
}
