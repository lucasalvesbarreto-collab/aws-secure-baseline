# Evidências

Cada arquivo aqui prova que um controle **funciona**, não só que ele está escrito no código. Os nomes seguem o padrão `etapaN-NN-o-que-prova.ext`.

> Todas as evidências foram geradas no emulador MiniStack ou no GitHub. Não há dados reais de conta AWS, nem dados pessoais.

## Etapa 1 — bucket de state

| Arquivo | O que prova |
|---|---|
| [etapa1-prevent-destroy.txt](etapa1-prevent-destroy.txt) | `terraform destroy` no bootstrap é recusado: o bucket de state tem `prevent_destroy` |

## Etapa 3 — OIDC e roles do pipeline

| Arquivo | O que prova |
|---|---|
| [etapa3-bloqueio-curinga.txt](etapa3-bloqueio-curinga.txt) | `github_owner = "*"` é rejeitado na validação, antes de chegar à AWS. Sem isso, qualquer repositório poderia assumir a role |
| [etapa3-trust-policy-apply.json](etapa3-trust-policy-apply.json) | A trust policy da role de apply aceita só `repo:<dono>/<repo>:environment:dev`, com `StringEquals` |

## Etapa 4 — pipeline e proteção da branch

| Arquivo | O que prova |
|---|---|
| [etapa4-01-pipeline-main-push.png](etapa4-01-pipeline-main-push.png) | Pipeline verde na `main`: lint → security → integration |
| [etapa4-02-pr1-comentario-plan.png](etapa4-02-pr1-comentario-plan.png) | O plan é comentado automaticamente no PR |
| [etapa4-03-pr1-checks-merge.png](etapa4-03-pr1-checks-merge.png) | Os checks obrigatórios passaram antes do merge |
| [etapa4-04-checkov-teste-positivo.png](etapa4-04-checkov-teste-positivo.png) | Checkov aprovando o código correto |
| [etapa4-05-protecao-exige-pr.png](etapa4-05-protecao-exige-pr.png) | A `main` exige pull request |
| [etapa4-06-protecao-status-checks.png](etapa4-06-protecao-status-checks.png) | Os 3 checks são obrigatórios, com a branch atualizada |
| [etapa4-07-protecao-sem-bypass.png](etapa4-07-protecao-sem-bypass.png) | Nem administradores podem pular as regras |
| [etapa4-08-push-direto-recusado.png](etapa4-08-push-direto-recusado.png) | Push direto na `main` é recusado (GH006) |
| [etapa4-09-teste-negativo-checkov-log.jpg](etapa4-09-teste-negativo-checkov-log.jpg) | Teste negativo: SG com SSH aberto para `0.0.0.0/0` reprovado (CKV_AWS_24 FAILED) |
| [etapa4-10-teste-negativo-merge-bloqueado.jpg](etapa4-10-teste-negativo-merge-bloqueado.jpg) | Com o Checkov reprovado, o merge fica bloqueado |

## Etapa 5 — auditoria

| Evidência | O que prova |
|---|---|
| Passo "Conferir os controles de auditoria (etapa 5)" no job `integration` do PR #4 | Flow log `ALL` gravando em `vpc-flow-logs/`; access logs do state ligados; trilha multi-região com validação; *data events* no bucket de state |
| `etapa5-controles-auditoria.txt` *(pendente: gerar na VM)* | A mesma verificação feita localmente, depois do apply manual |

## Como gerar uma evidência nova

1. Rode o comando que demonstra o controle e salve a saída: `comando 2>&1 | tee docs/evidencias/etapaN-NN-descricao.txt`.
2. Confira se a saída não tem segredos, IDs de conta reais nem dados pessoais.
3. Adicione uma linha nesta tabela dizendo **o que** o arquivo prova.
