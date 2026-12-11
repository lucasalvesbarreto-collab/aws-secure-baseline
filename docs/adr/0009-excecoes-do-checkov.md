# 0009 — Exceções do Checkov: skip justificado, nunca supressão silenciosa

- **Status:** Aceita
- **Data:** 2026-12 (registrada retroativamente na etapa 6)

## Contexto

O Checkov aplica regras genéricas. Algumas não se aplicam ao contexto, ou o custo de atender não se justifica num laboratório. Desligar regras em massa, ou deixar o scanner em modo "só avisa", ensina o time a ignorar o scanner.

## Decisão

- Toda exceção é **inline**, no recurso, com o ID e a justificativa no próprio comentário de skip, visível no code review.
- **Soft-fail** só como dívida temporária, com data para acabar (foi usado nas etapas 4 e 5 para CKV2_AWS_11 e CKV_AWS_18 e removido na etapa 5).
- A configuração vive em `.checkov.yaml`, igual no CI e na máquina local.
- O teste negativo da etapa 4 (SSH aberto para `0.0.0.0/0`) provou que o Checkov bloqueia o merge.

## Exceções vigentes (13)

| Regra | Onde | Justificativa resumida |
|---|---|---|
| CKV_AWS_144 | bucket de state, bucket de logs | Replicação entre regiões dobra o custo; o versionamento já permite recuperar |
| CKV_AWS_145 | bucket de state, bucket de logs | SSE-S3 por custo (ADR 0006) |
| CKV2_AWS_62 | bucket de state, bucket de logs | Notificações de evento não agregam; alertas virão do Wazuh |
| CKV_AWS_18 | bucket de logs | Registrar o acesso ao bucket de logs nele mesmo cria um laço; o acesso fica no CloudTrail |
| CKV_AWS_35 | CloudTrail | SSE-S3 por custo; a integridade vem da validação de arquivos |
| CKV_AWS_252 | CloudTrail | Sem SNS: o Wazuh lê do bucket |
| CKV2_AWS_10 | CloudTrail | CloudWatch Logs cobra por GB; os alertas virão do Wazuh |
| CKV2_AWS_5 | SG da aplicação | Criado para as próximas cargas; ainda não há recurso para anexar |
| CKV_AWS_356 | políticas de plan e de apply | `Resource "*"` só onde a AWS não aceita ARN; controles compensatórios na ADR 0004 |

## Consequências

- ✅ O resultado do scanner é confiável: 0 reprovados significa realmente 0.
- ✅ O reviewer vê a justificativa no diff e pode contestá-la.
- ⚠️ Um comentário contendo o formato literal de skip, mesmo como exemplo, faz o parser do Checkov 3.4.14 falhar. Por isso, exemplos de skip ficam fora de arquivos `.tf`.
- 🔁 Cada exceção deve ser reavaliada quando o projeto for para a AWS real com dados reais.
