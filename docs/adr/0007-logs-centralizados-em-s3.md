# 0007 — Logs centralizados em S3: Flow Logs, CloudTrail e access logs

- **Status:** Aceita
- **Data:** 2026-12 (etapa 5)

## Contexto

Sem logs, um incidente não é investigável. Três perguntas precisavam de resposta:

1. **Quem fez o quê na conta?** → CloudTrail
2. **Quem falou com quem na rede?** → VPC Flow Logs
3. **Quem leu o state (o mapa da infraestrutura)?** → S3 access logs e CloudTrail *data events*

O atacante tenta apagar rastros (MITRE ATT&CK T1070) e desligar a auditoria (T1562.008). Os logs precisam sobreviver a isso. O consumo previsto é pelo Wazuh.

## Decisão

- **Bucket central** `<projeto>-logs-<conta>`, criado no `bootstrap`, com prefixos `cloudtrail/`, `vpc-flow-logs/` e `s3-access/`. Tem versionamento, SSE, retenção de 365 dias (mínimo de 90 validado), `prevent_destroy` e **Deny de `DeleteObject`/`DeleteObjectVersion` para qualquer principal**.
- Escrita só pelos **serviços** da AWS, com `aws:SourceArn`/`aws:SourceAccount` para evitar *confused deputy*.
- **CloudTrail:** multi-região, eventos globais, validação de integridade, management events e *data events* **só** no bucket de state.
- **VPC Flow Logs:** tráfego `ALL`, destino S3, agregação de 10 minutos, partição por hora.
- **Role do pipeline:** `Deny cloudtrail:*` e Deny de escrita, exclusão e alteração de policy no bucket de logs.

## Alternativas consideradas

| Alternativa | Por que não |
|---|---|
| CloudWatch Logs | Cobrado por GB ingerido; o S3 é bem mais barato para guardar por meses e o Wazuh lê do S3 |
| Flow Logs só `REJECT` | Esconde exfiltração, que é tráfego **aceito** |
| Data events em todos os buckets | Custo por volume sem necessidade |
| Conta separada para logs (Log Archive) | É o ideal, mas exige AWS Organizations; fica como evolução |

## Consequências

- ✅ Controles do Checkov CKV2_AWS_11 e CKV_AWS_18 atendidos; o soft-fail foi removido.
- ✅ Nem o pipeline, nem um admin que siga as policies, apaga logs dentro da retenção.
- ⚠️ Flow Logs e CloudTrail contêm IPs e identidades: são **dados pessoais** à luz da LGPD. A retenção de 365 dias precisa de finalidade documentada (segurança) e acesso restrito.
- ⚠️ No MiniStack, as bucket policies não são aplicadas: o Deny de exclusão só é provado na AWS real.
- ⚠️ Como bootstrap e audit são stacks diferentes, o nome da trilha fica duplicado nos dois (ver ADR 0003).
- 🔁 **Rever quando** houver mais de uma conta: mover o bucket para uma conta Log Archive com S3 Object Lock.
