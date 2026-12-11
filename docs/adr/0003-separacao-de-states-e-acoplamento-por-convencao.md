# 0003 — Quatro states separados, ligados por convenção de nomes

- **Status:** Aceita
- **Data:** 2026-12 (registrada retroativamente na etapa 6)

## Contexto

Um state único juntaria a rede (que muda sempre e é aplicada pelo pipeline) com as permissões do pipeline e com a auditoria (que nunca deveriam ser alteradas pelo pipeline). Quem tem acesso a um state tem acesso a tudo o que está nele.

## Decisão

| Stack | Chave no bucket | Quem aplica |
|---|---|---|
| `bootstrap` | (state local) | humano, uma vez |
| `global/identity` | `global/identity/terraform.tfstate` | só humano |
| `global/audit` | `global/audit/terraform.tfstate` | só humano |
| `envs/dev` | `envs/dev/network/terraform.tfstate` | pipeline, com aprovação |

As roles do pipeline só têm permissão sobre objetos `envs/*`. Os stacks descobrem os recursos uns dos outros **calculando os nomes** a partir de `project_name` e do ID da conta (`data.aws_caller_identity`), e não lendo o state alheio.

## Alternativas consideradas

| Alternativa | Por que não |
|---|---|
| State único | O pipeline teria acesso às próprias permissões (escalada de privilégio) e à configuração da trilha |
| `terraform_remote_state` entre stacks | Exige que quem lê tenha `GetObject` no state do outro: o pipeline precisaria ler `global/*` |
| Terragrunt | Mais uma ferramenta para aprender e operar, sem necessidade demonstrada (YAGNI) |

## Consequências

- ✅ Raio de impacto menor: um PR comprometido não lê nem altera identity ou audit.
- ✅ Planos menores e mais rápidos, e menos risco em cada apply.
- ⚠️ **Acoplamento implícito:** se `project_name` ou `local.trail_name` mudarem em um stack e não em outro, a bucket policy de logs para de aceitar a trilha. Mitigação: os nomes estão em `locals` comentados, e o CI aplica os quatro stacks juntos em cada PR.
- ⚠️ A ordem de aplicação precisa ser respeitada: bootstrap → identity → audit → dev.
- 🔁 **Rever quando** surgirem vários ambientes (`staging`, `prod`): avaliar o SSM Parameter Store como "registro" de saídas, com leitura restrita por prefixo.
