# 0008 — Versões fixadas por SHA e digest (supply chain)

- **Status:** Aceita
- **Data:** 2026-12 (registrada retroativamente na etapa 6)

## Contexto

Tags como `v4`, `latest` ou `~> 6.0` são **mutáveis**: quem controla o repositório de origem pode apontá-las para outro código. Já houve ataques reais em que uma action popular do GitHub teve tags reescritas para vazar segredos de milhares de pipelines.

## Decisão

| Dependência | Como é fixada |
|---|---|
| GitHub Actions | SHA de commit completo, com a versão em comentário (`@3d3c42e… # v7.0.1`) |
| Imagem do MiniStack (VM e CI) | `@sha256:<digest>` |
| Terraform, TFLint, Checkov no CI | Versão exata em `env` (`1.17.3`, `v0.66.0`, `3.4.14`) |
| Providers Terraform | `.terraform.lock.hcl` versionado em cada stack, com os hashes; os 4 stacks usam o mesmo arquivo (`hashicorp/aws 6.75.0`) |
| Plugin AWS do TFLint | Versão fixa no `.tflint.hcl` |

## Alternativas consideradas

| Alternativa | Por que não |
|---|---|
| Tags de versão (`@v7`) | Mutáveis |
| `latest` | Mutável e imprevisível: o build de amanhã é diferente do de hoje |

## Consequências

- ✅ Builds reproduzíveis: o CI usa exatamente os mesmos binários que a VM.
- ⚠️ Atualizar exige trabalho: descobrir o novo SHA, ler o changelog e abrir um PR.
- 🔁 **Melhoria:** Dependabot ou Renovate para propor as atualizações de SHA automaticamente, sempre passando pelo pipeline.
