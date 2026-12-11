# Architecture Decision Records (ADRs)

Uma ADR registra **uma** decisão de arquitetura: o contexto em que ela foi tomada, as alternativas, o que foi escolhido e as consequências, inclusive as ruins. Ela serve para que, daqui a um ano, ninguém (nem você) desfaça uma decisão sem entender por que ela existe.

Regras deste repositório:

- Uma ADR **não é editada** depois de aceita. Se a decisão mudar, escreva uma nova ADR e marque a antiga como `Substituída por NNNN`.
- Numeração sequencial, com nome em kebab-case: `NNNN-titulo-curto.md`.
- As ADRs 0001 a 0009 foram escritas na etapa 6, registrando decisões tomadas nas etapas 1 a 5.

| # | Decisão | Status |
|---|---|---|
| [0001](0001-emulador-ministack.md) | Desenvolver e testar no MiniStack | Aceita |
| [0002](0002-state-em-s3-com-lock-nativo.md) | State em S3 com lock nativo | Aceita |
| [0003](0003-separacao-de-states-e-acoplamento-por-convencao.md) | Quatro states, ligados por convenção de nomes | Aceita |
| [0004](0004-oidc-duas-roles-e-identity-so-humano.md) | OIDC com duas roles; identity só por humano | Aceita |
| [0005](0005-rede-sem-nat-gateway.md) | Rede sem NAT Gateway | Aceita |
| [0006](0006-sse-s3-em-vez-de-kms.md) | SSE-S3 em vez de KMS | Aceita |
| [0007](0007-logs-centralizados-em-s3.md) | Logs centralizados em S3 | Aceita |
| [0008](0008-pinning-para-supply-chain.md) | Pinning por SHA e digest | Aceita |
| [0009](0009-excecoes-do-checkov.md) | Exceções do Checkov | Aceita |

## Modelo

```markdown
# NNNN — Título no imperativo

- **Status:** Proposta | Aceita | Substituída por NNNN
- **Data:** AAAA-MM

## Contexto
Qual problema, quais restrições (custo, prazo, segurança, quem opera).

## Decisão
O que foi escolhido, em uma ou duas frases.

## Alternativas consideradas
| Alternativa | Por que não |
|---|---|

## Consequências
- Positivas
- Negativas e riscos aceitos
- O que faria rever esta decisão
```
