# aws-secure-baseline

Infraestrutura AWS **segura por padrão**, escrita em Terraform, com pipeline de CI/CD que testa segurança em cada pull request e autenticação na nuvem **sem nenhuma chave guardada** (OIDC).

O projeto roda inteiro no emulador local **MiniStack**, sem conta AWS e sem custo. Para ir à AWS real, basta trocar uma variável (`use_local_emulator = false`) e configurar os backends: o código é o mesmo.

> Projeto de portfólio DevSecOps. Cada decisão de arquitetura está registrada em [ADRs](docs/adr/), e cada controle de segurança tem evidência em [docs/evidencias](docs/evidencias/).

---

## Sumário

- [O que este projeto entrega](#o-que-este-projeto-entrega)
- [Arquitetura](#arquitetura)
- [Controles de segurança e ameaças cobertas](#controles-de-segurança-e-ameaças-cobertas)
- [Pipeline de CI/CD](#pipeline-de-cicd)
- [Estrutura do repositório](#estrutura-do-repositório)
- [Como rodar localmente (MiniStack)](#como-rodar-localmente-ministack)
- [Do emulador para a AWS real](#do-emulador-para-a-aws-real)
- [Decisões de arquitetura (ADRs)](#decisões-de-arquitetura-adrs)
- [Limitações conhecidas](#limitações-conhecidas)
- [Próximos passos](#próximos-passos)

---

## O que este projeto entrega

| Camada | O que existe | Onde |
|---|---|---|
| **State remoto** | Bucket S3 versionado, criptografado, HTTPS obrigatório, `prevent_destroy`, lock nativo (`use_lockfile`) | `bootstrap/` |
| **Logs centrais** | Bucket de logs com retenção, versionamento e *Deny* de exclusão | `bootstrap/logs.tf` |
| **Rede** | VPC em 2 AZs, sub-redes públicas e privadas, **sem NAT Gateway**, S3 Gateway Endpoint, SG padrão desarmado, VPC Flow Logs | `modules/network`, `envs/dev` |
| **Identidade do pipeline** | Provedor OIDC do GitHub + role de *plan* (leitura) e role de *apply* (só no Environment aprovado), nenhuma ação IAM | `modules/github-oidc`, `global/identity` |
| **Auditoria** | CloudTrail multi-região, com validação de integridade e *data events* no bucket de state | `global/audit` |
| **CI/CD** | fmt, validate, TFLint, Checkov, teste de integração no emulador, teste de idempotência, verificação dos controles, comentário do plan no PR | `.github/workflows/terraform.yml` |

---

## Arquitetura

### Recursos na conta

```mermaid
flowchart TB
    subgraph GH["GitHub"]
        PR["Pull request / push na main"]
        GHA["GitHub Actions"]
        PR --> GHA
    end

    subgraph AWS["Conta AWS (ou MiniStack)"]
        subgraph IAM["global/identity — aplicado só por humano"]
            OIDC["Provedor OIDC<br/>token.actions.githubusercontent.com"]
            RPLAN["Role plan<br/>(somente leitura)"]
            RAPPLY["Role apply<br/>(Environment dev + aprovação)"]
            OIDC --> RPLAN
            OIDC --> RAPPLY
        end

        subgraph BOOT["bootstrap — state local, roda uma vez"]
            STATE[("S3 tfstate<br/>versionado · SSE · HTTPS<br/>prevent_destroy")]
            LOGS[("S3 logs<br/>retenção 365 d<br/>Deny de exclusão")]
        end

        subgraph AUDIT["global/audit — aplicado só por humano"]
            TRAIL["CloudTrail<br/>multi-região · validação de integridade"]
        end

        subgraph DEV["envs/dev — aplicado pelo pipeline"]
            subgraph VPC["VPC 10.0.0.0/16"]
                PUB["Sub-redes públicas<br/>10.0.0.0/24 · 10.0.1.0/24"]
                PRIV["Sub-redes privadas<br/>10.0.10.0/24 · 10.0.11.0/24<br/>(sem rota para a internet)"]
            end
            IGW["Internet Gateway"]
            VPCE["S3 Gateway Endpoint"]
            FL["VPC Flow Logs (ALL)"]
            IGW --- PUB
            PRIV --- VPCE
            VPC --> FL
        end
    end

    GHA -- "AssumeRoleWithWebIdentity<br/>(credencial temporária)" --> OIDC
    RPLAN -. "lê envs/*" .-> STATE
    RAPPLY -- "lê/grava envs/*" --> STATE
    RAPPLY --> DEV

    STATE -- "S3 access logs" --> LOGS
    FL -- "vpc-flow-logs/" --> LOGS
    TRAIL -- "cloudtrail/" --> LOGS
    TRAIL -. "data events" .-> STATE
```

### Por que quatro states separados

| Stack | State | Quem aplica | Motivo |
|---|---|---|---|
| `bootstrap` | local (arquivo na máquina) | humano, uma vez | cria o bucket onde os outros states moram (problema do ovo e da galinha) |
| `global/identity` | S3, chave `global/identity/` | **só humano** | define as permissões do próprio pipeline: se o pipeline pudesse alterá-lo, poderia se dar mais poder |
| `global/audit` | S3, chave `global/audit/` | **só humano** | a trilha de auditoria vigia o pipeline: quem é vigiado não pode desligar a câmera |
| `envs/dev` | S3, chave `envs/dev/` | pipeline (com aprovação) | infraestrutura do ambiente |

As roles do pipeline só alcançam objetos sob `envs/*` no bucket de state. Os stacks se encontram por **convenção de nomes** (`<projeto>-tfstate-<conta>`, `<projeto>-logs-<conta>`, `<projeto>-trail`), não por `terraform_remote_state`. Detalhes na [ADR 0003](docs/adr/0003-separacao-de-states-e-acoplamento-por-convencao.md).

---

## Controles de segurança e ameaças cobertas

| Ameaça | Controle | Referência |
|---|---|---|
| Chave de acesso vazada do CI | OIDC: credencial temporária (≤ 1 h), nenhum segredo guardado | [ADR 0004](docs/adr/0004-oidc-duas-roles-e-identity-so-humano.md) |
| Qualquer repositório assumir a role | Trust policy com `StringEquals` no `sub` (sem curinga) + validação que rejeita `*` | [evidência](docs/evidencias/etapa3-bloqueio-curinga.txt) |
| PR malicioso alterando a nuvem | Role de *plan* só lê; *apply* exige Environment `dev` com aprovação humana | ADR 0004 |
| Escalada de privilégio pelo pipeline | `Deny iam:*` explícito; identity fora do alcance do pipeline | ADR 0004 |
| Apagar ou adulterar o state | versionamento, `prevent_destroy`, Deny de `DeleteBucket`/`PutBucketPolicy`/`DeleteObjectVersion`… | [evidência](docs/evidencias/etapa1-prevent-destroy.txt) |
| Leitura do state fora do pipeline | S3 access logs + CloudTrail *data events* no bucket de state | [ADR 0007](docs/adr/0007-logs-centralizados-em-s3.md) |
| Apagar rastros — **MITRE ATT&CK T1070** | Deny de exclusão no bucket de logs; versionamento; validação de integridade do CloudTrail | ADR 0007 |
| Desligar a auditoria — **T1562.008** | `Deny cloudtrail:*` e Deny de escrita no bucket de logs para o pipeline | ADR 0007 |
| Varredura de rede — **T1046** / exfiltração — **T1048** | VPC Flow Logs com tráfego ALL (aceito e rejeitado) | ADR 0007 |
| Servidor privado comprometido baixando ferramentas / exfiltrando | Sub-redes privadas sem NAT; S3 só pelo Gateway Endpoint | [ADR 0005](docs/adr/0005-rede-sem-nat-gateway.md) |
| Recurso novo exposto por engano | SG padrão sem regras; `map_public_ip_on_launch = false`; regras com descrição | CIS AWS Foundations |
| Action ou imagem adulterada (supply chain) | Actions fixadas por SHA; imagem do MiniStack por digest; lock file de providers versionado | [ADR 0008](docs/adr/0008-pinning-para-supply-chain.md) |
| Código inseguro chegando na `main` | Checkov bloqueia o merge; proteção de branch sem bypass | [evidências da etapa 4](docs/evidencias/) |

Resultado do Checkov na etapa 5: **131 aprovados, 0 reprovados, 13 exceções**, todas justificadas no código ([ADR 0009](docs/adr/0009-excecoes-do-checkov.md)).

---

## Pipeline de CI/CD

```mermaid
flowchart LR
    A["PR ou push na main"] --> L["lint<br/>fmt · validate · tflint"]
    A --> S["security<br/>checkov"]
    L --> I
    S --> I["integration (MiniStack)<br/>bootstrap → identity → audit → dev<br/>idempotência · controles de auditoria"]
    I -->|"PR"| C["comenta o plan no PR"]
    I -->|"ENABLE_AWS_DEPLOY = true"| P["aws-plan<br/>OIDC, role de leitura"]
    P -->|"push na main"| AP["aws-apply<br/>Environment dev:<br/>aprovação humana"]
```

- **Permissões mínimas:** o token do GitHub começa com `permissions: {}`; cada job pede só o que usa.
- **Idempotência:** depois do apply, um segundo `plan -detailed-exitcode` precisa sair com código 0.
- **Teste do resultado, não só do código:** o job confere com AWS CLI + `jq -e` que o flow log, os access logs, a trilha e os *data events* existem e estão ligados.
- **Proteção da `main`:** exige PR e os 3 checks (`lint`, `security`, `integration`), sem bypass. Push direto é recusado (GH006).
- Os jobs `aws-*` ficam desligados até existir conta AWS (variável de repositório `ENABLE_AWS_DEPLOY`).

---

## Estrutura do repositório

```
.
├── bootstrap/            # bucket de state + bucket de logs (state local)
├── global/
│   ├── identity/         # OIDC + roles do pipeline (aplicado só por humano)
│   └── audit/            # CloudTrail (aplicado só por humano)
├── envs/
│   └── dev/              # ambiente dev: chama o módulo de rede
├── modules/
│   ├── network/          # VPC, sub-redes, rotas, endpoint, SG, flow logs
│   └── github-oidc/      # provedor OIDC, roles e políticas
├── local-emulator/       # docker-compose do MiniStack (porta só em 127.0.0.1)
├── docs/
│   ├── adr/              # decisões de arquitetura
│   └── evidencias/       # provas de que os controles funcionam
├── .github/workflows/    # pipeline
├── .checkov.yaml         # configuração do Checkov (igual no CI e local)
└── .tflint.hcl           # configuração do TFLint
```

---

## Como rodar localmente (MiniStack)

**Pré-requisitos:** Docker com Compose, Terraform `1.17.3` (versão do CI), AWS CLI, `jq` e Git.

```bash
git clone https://github.com/lucasalvesbarreto-collab/aws-secure-baseline.git
cd aws-secure-baseline

# 1) Emulador (escuta só em 127.0.0.1:4566)
docker compose -f local-emulator/docker-compose.yml up -d
curl -fsS http://localhost:4566/_ministack/health >/dev/null && echo "MiniStack OK"

# 2) Fundação: bucket de state e bucket de logs (state local)
cd bootstrap
cp terraform.tfvars.example terraform.tfvars
terraform init && terraform apply

# 3) Identidade do pipeline
cd ../global/identity
cp terraform.tfvars.example terraform.tfvars
terraform init -backend-config=backend-emulator.hcl && terraform apply

# 4) Trilha de auditoria
cd ../audit
cp terraform.tfvars.example terraform.tfvars
terraform init -backend-config=backend-emulator.hcl && terraform apply

# 5) Ambiente dev
cd ../../envs/dev
cp terraform.tfvars.example terraform.tfvars
terraform init -backend-config=backend-emulator.hcl && terraform apply

# 6) Contorno do MiniStack 1.6.1 (ignora tags no CreateFlowLogs) e teste de idempotência
terraform apply -target=module.network.aws_flow_log.this
terraform plan -detailed-exitcode; echo "exit=$?"   # esperado: exit=0
```

A ordem importa: cada stack depende do anterior (state → identity → audit → dev).

**Desligar sem perder dados:** `docker compose -f local-emulator/docker-compose.yml stop`.

> ⚠️ `docker compose down` remove o container. O bucket de state tem `prevent_destroy`, e `terraform destroy` no bootstrap é recusado de propósito ([evidência](docs/evidencias/etapa1-prevent-destroy.txt)).

---

## Do emulador para a AWS real

1. Aplique o `bootstrap` com `use_local_emulator = false`, usando credencial de administrador **só nesse momento**.
2. Em cada stack com backend remoto: `cp backend-aws.hcl.example backend-aws.hcl`, troque `<ID_DA_CONTA>` e rode `terraform init -backend-config=backend-aws.hcl -reconfigure`.
3. Aplique `global/identity` e `global/audit` com `use_local_emulator = false`. Os dois continuam sendo aplicados só por você.
4. No GitHub, em *Settings → Secrets and variables → Actions → Variables*, crie as variáveis `ENABLE_AWS_DEPLOY=true`, `AWS_PLAN_ROLE_ARN`, `AWS_APPLY_ROLE_ARN` e `TF_STATE_BUCKET`, todas com valores lidos de `terraform output`. Nenhuma delas é segredo.
5. Em *Settings → Environments → dev*, configure *Required reviewers*.
6. Na AWS real, valide o que o emulador não aplica (veja [Limitações](#limitações-conhecidas)).

---

## Decisões de arquitetura (ADRs)

| # | Decisão |
|---|---|
| [0001](docs/adr/0001-emulador-ministack.md) | Desenvolver e testar no MiniStack em vez de uma conta AWS |
| [0002](docs/adr/0002-state-em-s3-com-lock-nativo.md) | State em S3 com lock nativo (`use_lockfile`), sem DynamoDB |
| [0003](docs/adr/0003-separacao-de-states-e-acoplamento-por-convencao.md) | Quatro states separados, ligados por convenção de nomes |
| [0004](docs/adr/0004-oidc-duas-roles-e-identity-so-humano.md) | OIDC com duas roles; identidade aplicada só por humano |
| [0005](docs/adr/0005-rede-sem-nat-gateway.md) | Rede sem NAT Gateway, com S3 Gateway Endpoint |
| [0006](docs/adr/0006-sse-s3-em-vez-de-kms.md) | Criptografia SSE-S3 em vez de KMS |
| [0007](docs/adr/0007-logs-centralizados-em-s3.md) | Logs centralizados em S3: Flow Logs, CloudTrail e access logs |
| [0008](docs/adr/0008-pinning-para-supply-chain.md) | Versões fixadas por SHA e digest (supply chain) |
| [0009](docs/adr/0009-excecoes-do-checkov.md) | Exceções do Checkov: skip justificado, nunca supressão silenciosa |

---

## Limitações conhecidas

| Limitação | Impacto | Como validar na AWS real |
|---|---|---|
| O MiniStack aceita bucket policies, mas **não as aplica** | O Deny de exclusão de logs e a exigência de HTTPS não são testados no CI | `aws s3api delete-object` no bucket de logs deve dar `AccessDenied` |
| O IAM do MiniStack não é aplicado (`auth: disabled`) | Os Deny das roles (`iam:*`, `cloudtrail:*`) são revisados, não testados | IAM Policy Simulator ou chamada real com a role de apply |
| O MiniStack 1.6.1 ignora tags no `CreateFlowLogs` | O CI faz um apply extra só do flow log | Remover o passo quando `describe-flow-logs` devolver as tags |
| Ownership controls e public access block usam `count = 0` no emulador | Não são exercitados no CI | Aparecem no plan com `use_local_emulator = false` |
| Conta única | Não há conta separada para logs (*Log Archive*) | Evolução: AWS Organizations + Control Tower |

---

## Próximos passos

- Antes de ligar `ENABLE_AWS_DEPLOY`: tirar o `-lock=false` do job `aws-plan` ([ADR 0002](docs/adr/0002-state-em-s3-com-lock-nativo.md)).
- Teste negativo na AWS real: tentar apagar um log com a role de apply e esperar `AccessDenied`.
- Ingerir CloudTrail e Flow Logs no **Wazuh** (módulo `aws-s3`) e criar regras para T1562.008 e T1046 (projeto *attack-detection-lab*).
- KMS dedicada para logs e state ([ADR 0006](docs/adr/0006-sse-s3-em-vez-de-kms.md)).
- Job agregador `ci-ok` como único check obrigatório (hoje, um check *skipped* conta como aprovado).
- Próximo projeto do roteiro: cadeia de suprimento segura em Kubernetes.
