# 0002 — State em S3 com lock nativo (`use_lockfile`), sem DynamoDB

- **Status:** Aceita
- **Data:** 2026-12 (registrada retroativamente na etapa 6)

## Contexto

O state do Terraform é o mapa da infraestrutura. Pode conter segredos em texto puro e, se for corrompido, o Terraform "esquece" o que criou. Dois applies simultâneos sobre o mesmo state o corrompem. É preciso armazenamento durável, com histórico e com trava.

## Decisão

- State em um bucket S3 criado pelo `bootstrap` (que usa state local), com nome `<projeto>-tfstate-<id da conta>`.
- Trava com o **lock nativo do backend S3** (`use_lockfile = true`, disponível a partir do Terraform 1.10), que grava um arquivo `.tflock` ao lado do state.
- Proteções: versionamento, SSE, Deny de acesso sem HTTPS, `prevent_destroy`, retenção de versões antigas por 90 dias e, na AWS real, bloqueio de acesso público.

## Alternativas consideradas

| Alternativa | Por que não |
|---|---|
| Tabela DynamoDB para lock | Recurso a mais para criar, pagar e proteger; o lock por DynamoDB está obsoleto no backend S3 |
| HCP Terraform / Terraform Cloud | Dependência externa e conta a mais; o objetivo é aprender o modelo AWS-nativo |
| State local versionado no Git | State no Git vaza segredos e não tem trava |

## Consequências

- ✅ Um recurso a menos; o `.tflock` fica sob a mesma policy e o mesmo prefixo do state.
- ✅ Como até o `plan` cria o `.tflock`, a role de plan recebe escrita **só** em `envs/*.tflock`, e nunca no state.
- ⚠️ O próprio `bootstrap` fica com state local, guardado na máquina de quem aplicou. Perder esse arquivo não apaga o bucket, mas obriga a fazer `terraform import` para voltar a gerenciá-lo.
- ⚠️ **Inconsistência encontrada na revisão da etapa 6:** o job `aws-plan` roda com `-lock=false`, e o comentário no workflow diz que a role de plan não consegue criar o `.tflock`. Mas a policy da role **permite** `s3:PutObject` em `envs/*.tflock`. Sem trava, um plan pode ler o state no meio de um apply e mostrar um diff falso. Correção pendente, antes de ligar `ENABLE_AWS_DEPLOY`: remover o `-lock=false` (mantendo a permissão) e corrigir o comentário. O job ainda não roda, porque não há conta AWS.
