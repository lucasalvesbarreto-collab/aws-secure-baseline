# =============================================================================
# .tflint.hcl — configuração do TFLint (o "linter" do Terraform)
# =============================================================================
# terraform validate x TFLint x Checkov — cada um pega um tipo de problema:
#   validate -> o código é sintaticamente válido? As referências existem?
#   TFLint   -> boas práticas e ERROS QUE SÓ APARECERIAM NA AWS
#               (ex.: tipo de instância que não existe, variável declarada e
#               nunca usada, provider sem versão fixa)
#   Checkov  -> SEGURANÇA (bucket público, porta aberta, IAM amplo demais...)

config {
  # Analisa também o código dentro dos módulos chamados (modules/network,
  # modules/github-oidc), e não só os arquivos da pasta atual.
  call_module_type = "local"
}

# Regras da própria linguagem Terraform. "recommended" = conjunto padrão:
# variáveis sem uso, providers sem versão, sintaxe obsoleta, etc.
plugin "terraform" {
  enabled = true
  preset  = "recommended"
}

# Regras específicas da AWS. A versão é FIXA (supply chain, de novo):
# o plugin é um binário baixado do GitHub, e o TFLint confere a assinatura.
plugin "aws" {
  enabled = true
  version = "0.50.0"
  source  = "github.com/terraform-linters/tflint-ruleset-aws"
}
