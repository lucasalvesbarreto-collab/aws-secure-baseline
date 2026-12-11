# 0006 — Criptografia SSE-S3 em vez de KMS

- **Status:** Aceita
- **Data:** 2026-12 (registrada retroativamente na etapa 6)

## Contexto

Os buckets de state e de logs precisam de criptografia em repouso. A AWS oferece SSE-S3 (chave gerenciada pelo S3, sem custo) e SSE-KMS (chave no KMS, cerca de US$ 1 por mês por chave mais requisições; confira os preços atuais). O Checkov pede KMS (CKV_AWS_145 nos buckets, CKV_AWS_35 na trilha).

## Decisão

Usar **SSE-S3 (AES256)** nos dois buckets e na trilha, e registrar as exceções do Checkov com justificativa.

## Alternativas consideradas

| Alternativa | Por que não (por enquanto) |
|---|---|
| SSE-KMS com chave gerenciada pela AWS (`aws/s3`) | Ganho pequeno: não dá para restringir quem usa a chave |
| SSE-KMS com chave do cliente (CMK) | Melhor controle, mas custo, policy de chave a mais e risco de bloqueio se a policy da chave estiver errada |

## Consequências

- ✅ Sem custo; sem risco de perder acesso aos logs por erro na policy da chave.
- ⚠️ Quem tiver `s3:GetObject` lê os dados: não existe a segunda barreira (`kms:Decrypt`) nem o registro de uso da chave no CloudTrail.
- ⚠️ A integridade dos logs da trilha vem da validação de arquivos (digest assinado), não da criptografia.
- 🔁 **Rever quando** houver dados reais ou exigência de conformidade: CMK dedicada para logs, com policy que só permita `kms:Decrypt` à role de investigação.
