# 0005 — Rede sem NAT Gateway, com S3 Gateway Endpoint

- **Status:** Aceita
- **Data:** 2026-12 (registrada retroativamente na etapa 6)

## Contexto

Uma VPC padrão de duas camadas coloca um NAT Gateway por AZ para dar saída à internet às sub-redes privadas. O NAT cobra por hora mesmo parado (cerca de US$ 30 por mês cada, mais o tráfego processado; confira a página de preços da AWS). Nada neste projeto precisa sair para a internet a partir das sub-redes privadas.

## Decisão

- VPC `/16` em 2 AZs. Sub-redes públicas `x.x.0.0/24` e `x.x.1.0/24`, privadas `x.x.10.0/24` e `x.x.11.0/24`, calculadas com `cidrsubnet`.
- **Nenhum NAT:** a tabela de rotas privada só conhece a rota local.
- Acesso ao S3 a partir das privadas pelo **Gateway Endpoint** (gratuito, tráfego dentro da rede AWS).
- SG padrão adotado e esvaziado; `map_public_ip_on_launch = false` em todas as sub-redes.

## Alternativas consideradas

| Alternativa | Por que não |
|---|---|
| NAT Gateway por AZ | Custo fixo alto sem necessidade; caminho de exfiltração |
| Um NAT só | Ainda custa, e vira ponto único de falha entre AZs |
| NAT instance (EC2) | Servidor a mais para corrigir e endurecer |
| Interface endpoints para cada serviço | Cobrados por hora e por AZ; só quando houver serviço que precise |

## Consequências

- ✅ Custo fixo de rede zero.
- ✅ Um servidor privado comprometido não baixa ferramentas nem envia dados para fora (dificulta T1105 e T1048).
- ⚠️ Cargas privadas que precisarem de pacotes ou APIs externas vão falhar até existir endpoint ou proxy. Isso é decisão consciente, não esquecimento.
- 🔁 **Rever quando** houver carga privada que precise de internet: preferir endpoints específicos (ECR, SSM, STS) ou um proxy de saída com lista de destinos permitidos, antes de um NAT.
