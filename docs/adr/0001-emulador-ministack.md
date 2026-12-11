# 0001 — Desenvolver e testar no MiniStack em vez de uma conta AWS

- **Status:** Aceita
- **Data:** 2026-12 (registrada retroativamente na etapa 6)

## Contexto

O cadastro na AWS falhou no início do projeto. Mesmo com conta, laboratório na nuvem tem riscos para um projeto de estudo: custo inesperado (um NAT Gateway esquecido cobra por hora) e credenciais reais na máquina de desenvolvimento.

Requisitos: rodar S3, STS, EC2/VPC, IAM e CloudTrail localmente, sem conta, sem token, e com o **mesmo código** que depois iria para a AWS real.

## Decisão

Usar o **MiniStack 1.6.1** (licença MIT) em container Docker, com a imagem fixada por digest e a porta publicada só em `127.0.0.1:4566`. O provider AWS aponta para o emulador quando `use_local_emulator = true`, por meio de um bloco `dynamic "endpoints"`. Com `false`, o mesmo código fala com a AWS real.

## Alternativas consideradas

| Alternativa | Por que não |
|---|---|
| Conta AWS (Free Tier) | Cadastro falhou; risco de custo e de credencial real no laboratório |
| LocalStack | Alternativa mais conhecida; o MiniStack já atendia aos serviços usados, sem cadastro nem token |
| Só análise estática (validate + Checkov) | Não pega erros de dependência entre stacks, de backend, de ordem de criação nem de idempotência |

## Consequências

- ✅ Custo zero; o CI sobe o mesmo emulador como *service container* e testa a cadeia inteira em cada PR.
- ✅ Credencial de emulador (`test`) é pública: não há segredo nenhum no repositório.
- ⚠️ O emulador **não aplica** bucket policies nem IAM. Os controles de negação são revisados, mas não testados (ver Limitações no README).
- ⚠️ Bugs do emulador viram ruído no CI. Exemplo: o 1.6.1 ignora tags no `CreateFlowLogs`, e o CI precisou de um apply extra com `-target` só nesse recurso.
- ⚠️ Recursos sem suporte no emulador (ownership controls, public access block) ficam com `count = 0` e não são exercitados.
- 🔁 **Rever quando** houver conta AWS: manter o MiniStack no CI de PR e adicionar uma conta *sandbox* para testes de policy.
