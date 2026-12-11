# 0004 — OIDC com duas roles; identidade aplicada só por humano

- **Status:** Aceita
- **Data:** 2026-12 (registrada retroativamente na etapa 6)

## Contexto

O pipeline precisa de credencial AWS. Access keys de usuário IAM guardadas nos Secrets do GitHub não expiram, precisam de rotação e funcionam de qualquer lugar. Vazamentos assim aparecem em logs, forks e dependências comprometidas.

## Decisão

- **Federação OIDC:** o GitHub emite um token assinado por execução; a AWS o troca por uma credencial temporária (`max_session_duration` entre 900 e 3600 s).
- **Duas roles (segregação de funções):**
  - `github-plan`: aceita `sub` igual a `repo:<dono>/<repo>:pull_request` ou `:ref:refs/heads/main`. Só lê o state de `envs/*`, escreve apenas `envs/*.tflock` e faz `ec2:Describe*`.
  - `github-apply`: aceita **somente** `repo:<dono>/<repo>:environment:dev`. O Environment `dev` exige aprovação humana. A lista de ações EC2 é fechada e travada por região.
- **Negações explícitas na role de apply:** `iam:*`, `cloudtrail:*`, alteração das proteções do bucket de state e escrita ou exclusão no bucket de logs.
- `global/identity` é aplicado **só por humano**.
- Trust policy com `StringEquals`, sem curingas; as variáveis `github_owner` e `github_repo` rejeitam `*`.

## Alternativas consideradas

| Alternativa | Por que não |
|---|---|
| Access key em GitHub Secrets | Segredo de longa duração, rotação manual, uso fora do pipeline possível |
| Uma role só (plan + apply) | Código não revisado de um PR rodaria com permissão de escrita |
| `StringLike` com `repo:<dono>/*` | Qualquer repositório do dono assumiria a role; esse erro já causou incidentes reais |
| Pipeline gerenciando o próprio IAM | Pipeline comprometido poderia se dar `AdministratorAccess` |

## Consequências

- ✅ Nenhum segredo de nuvem no GitHub; credencial vazada expira em até 1 hora.
- ✅ Um PR malicioso, no máximo, lê o state de `envs/*`.
- ⚠️ `Resource = "*"` nas ações `ec2:Describe*` e `ec2:Create*` (a AWS não aceita ARN antes de o recurso existir). Controles compensatórios: lista fechada de ações, `aws:RequestedRegion` e Deny explícitos. Achado CKV_AWS_356 justificado (ADR 0009).
- ⚠️ Toda mudança de permissão do pipeline depende de um humano rodar `global/identity`: é atrito intencional.
- 🔁 **Melhoria:** ABAC (condição por tag `Project`) para restringir as ações `Delete*` aos recursos do projeto.
