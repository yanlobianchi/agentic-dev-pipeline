# Referência

[English](reference.md) | Português

As estações, os scripts, os alvos de instalação e a estrutura. O [README](../README.pt-BR.md) mostra o que a esteira faz.

## Estações

| Estação | Skill | O que faz |
|---|---|---|
| Entrada | [`dev-ticket`](../skills/dev-ticket/SKILL.md) | Lê o status, os comentários e o handoff local; encaminha para a estação. |
| 1 | [`spec-ticket`](../skills/spec-ticket/SKILL.md) | Busca primeiro as decisões e as lições anteriores. Causa raiz para bugs, opções pesquisadas para trabalho complexo, critérios de aceite testáveis. Uma escolha cara de reverter ganha uma matriz de fatos e um ADR. |
| 2 | [`plan-ticket`](../skills/plan-ticket/SKILL.md) | Tarefas de cerca de um commit, cada uma com um teste e um comando que mostra o fim; a suposição mais arriscada vem primeiro. |
| 3 | [`implement-ticket`](../skills/implement-ticket/SKILL.md) | Linha de base, TDD, evidência só de saída vista, commit e push por tarefa, busca de credenciais. |
| 3 | [`team-ticket`](../skills/team-ticket/SKILL.md) | O mesmo com um agente por repositório, em paralelo; um coordenador revisa, faz os commits e responde às dúvidas de contrato. |
| 4 | [`self-review`](../skills/self-review/SKILL.md) | Verificador separado confere a spec e o plano; abre os PRs e publica o DevReport. |
| 5 | [`devcheck`](../skills/devcheck/SKILL.md) | Revisa os PRs, o impacto e a qualidade; faz o merge na branch de QA. |
| 5 | [`review-rubric`](../skills/review-rubric/SKILL.md) | O que conta como achado, com quais fatos, e o que bloqueia. |
| 6 | [`qa-ticket`](../skills/qa-ticket/SKILL.md) sobre [`qa-core`](../skills/qa-core/SKILL.md) | Gate, roteiro de teste a partir do DevReport, conferência da versão implantada, massa de dados, execução, veredito, relatório com capturas de tela. O conhecimento de cada time fica em um [perfil](../skills/qa-ticket/profiles/example.md). |
| 7 | [`ship-ticket`](../skills/ship-ticket/SKILL.md) | Merges, releases de bibliotecas, atualização de dependências, status de concluído. |
| — | [`retro-ticket`](../skills/retro-ticket/SKILL.md) | Sob pedido: transforma as lições registradas de um projeto em um PR aqui, com uma prova para cada mudança. Uma pessoa aprova. |
| — | [`git-conventions`](../skills/git-conventions/SKILL.md) | Branches, Conventional Commits com a chave do ticket, rodapés BREAKING CHANGE / DOWNTIME / RECREATE, commit de rodapé da release. |
| — | [`ste-writing`](../skills/ste-writing/SKILL.md) | Simplified Technical English para relatórios e comentários que pessoas leem. Também tem a regra da língua: a que a pessoa pedir. |

O QA roda em três modos: manual (pergunta antes de escrever no ticket), automático
(`--auto`, para um agente de chat ou uma fila de CI) e simulação (`DRY_RUN=1`, sem
nenhuma escrita). O QA automático e as capturas de tela no relatório são só para o Jira.
`QA_LANGUAGE` define a língua dos relatórios automáticos.

O ticket muda de status ao passar pelas estações:

[![Status do ticket: Backlog, Ready for Dev, In Progress, Peer Review, Ready for QA, QA, Ready for Release e Done. A dev-ticket leva o ticket de Backlog ou de Ready for Dev para In Progress. Sem QA manual, o ticket vai de Peer Review para Ready for Release. Um achado crítico em Peer Review ou uma reprovação em QA leva o ticket de volta para Ready for Dev.](images/status.pt-BR.svg)](https://miro.com/app/board/uXjVE-txlGw=/?moveToWidget=3458764694538303854)

## Scripts

Cada script responde a uma pergunta com um conjunto fixo de saídas:

[![Nove perguntas, o script que responde a cada uma e a saída dele: preflight.sh, gate.sh, deployed-version.sh, check-devreport-qa.sh, scan-credentials.sh, profile.sh, lessons.sh, publish-report.sh e memory.py.](images/scripts.pt-BR.svg)](https://miro.com/app/board/uXjVE-txlGw=/?moveToWidget=3458764694538303856)

| Script | Saída |
|---|---|
| `qa-core/scripts/preflight.sh` | `OK` / `MISSING` / `SKIP` por ferramenta e acesso |
| `qa-core/scripts/gate.sh <KEY> [--auto]` | `GO` · `STOP <reason>` · `SEND_BACK <gaps>` · `LOCAL_ONLY <reason>` · `ERROR` |
| `qa-core/scripts/deployed-version.sh` | `DEPLOYED` · `OUT` · `NOT_CHECKED` para o commit do ticket no cluster de QA |
| `qa-core/scripts/send-back.sh` | comenta as lacunas e devolve o ticket para o desenvolvimento |
| `qa-core/scripts/publish-report.sh` | anexa as capturas de tela, publica o relatório de QA, ajusta a largura das imagens, move o ticket |
| `dev-ticket/scripts/tracker.sh` | uma única interface de ticket para Jira (REST) e GitHub Issues (`gh`): ler, assumir, comentar, mudar o status, ligar um PR ([contrato](../skills/dev-ticket/references/tracker.md)) |
| `dev-ticket/scripts/lessons.sh` | confere as lições de um ticket e as registra em `docs/lessons/` do projeto: no PR do ticket ou em um PR pequeno depois do merge ([contrato](../skills/dev-ticket/references/lessons.md)) |
| `retro-ticket/scripts/retro.sh` | as lições que nenhuma retro tratou e o PR conferido de uma retro neste repositório |
| `spec-ticket/scripts/memory.py <ref> <palavra>...` | as 3 decisões ou lições do projeto que mais combinam com as palavras, com um trecho |
| `qa-core/scripts/jira.sh` | funções para carregar com `source`: comentar, anexar, transições (Ready for QA → QA → destino), fila |
| `devcheck/scripts/githost.sh` | uma única interface de PR para GitHub (`gh`) e Bitbucket (REST). Sem credencial ou login, o erro diz qual arquivo tem a configuração |
| `devcheck/scripts/scan-credentials.sh <base>` | possíveis credenciais no diff **e** no histórico da branch |
| `devcheck/scripts/check-devreport-qa.sh` | campos que faltam na seção de QA do DevReport |
| `devcheck/scripts/cleanup-worktrees.sh <SLUG> <repo>...` | remove os worktrees de um ticket; diz quais ficam, com o motivo |
| `qa-ticket/scripts/profile.sh <id> [--repo <clone>]` | o perfil de um ticket: branches, QA ligado ou desligado e os campos do time |
| `qa-ticket/hooks/block-production-hosts.py` | hook `PreToolUse`: as ferramentas de navegador nunca abrem a produção |
| `git-conventions/scripts/release-footer.sh` | o commit de rodapé da release, o último da branch de um serviço |

## Alvos de instalação

Cada execução instala um provedor e só mexe nas pastas dele:

| | Skills | Regras (`--rules`) | Agentes de papel |
|---|---|---|---|
| `claude` | `~/.claude/skills` | linha de importação em `~/.claude/CLAUDE.md` | `~/.claude/agents` |
| `codex` | `~/.agents/skills` | bloco em `~/.codex/AGENTS.md` | nenhum |
| `copilot` | `~/.copilot/skills` | bloco em `~/.copilot/copilot-instructions.md` | nenhum |
| `opencode` | `~/.config/opencode/skills` | bloco em `~/.config/opencode/AGENTS.md` | nenhum |

O Codex pode precisar do nome da skill: comece com `$dev-ticket PROJ-123`.
O alvo `copilot` foi testado só nas pastas e nos arquivos, não em uma sessão do
Copilot CLI. No OpenCode, um `AGENTS.md` novo toma o lugar do
`~/.claude/CLAUDE.md`: siga o aviso do `install.sh` para manter as suas regras
([detalhes, em inglês](configuration.md#install-targets)).

O `install.sh` cria links para as skills, então `git pull` as atualiza. Rode-o de novo quando um
pull adicionar ou mover uma skill ou um agente. No Codex, no Copilot e no OpenCode, as regras são uma
cópia: rode-o de novo com `--rules` depois de cada pull. Ele é idempotente e nunca
substitui uma skill que não criou. `--uninstall` remove só o que ele
instalou para o alvo.

## Estrutura

As skills são as mesmas nos quatro agentes, e scripts as conectam ao
tracker, ao host do git e ao cluster de QA:

[![Arquitetura: o install.sh instala as skills e as regras do repositório no Claude Code, no Codex CLI, no Copilot CLI e no OpenCode. As mesmas estações rodam nos quatro agentes, com a configuração do pipeline.env e do perfil do time. Elas usam tracker.sh para Jira e GitHub Issues, githost.sh para PRs do GitHub e do Bitbucket e deployed-version.sh para o cluster de QA no Kubernetes.](images/architecture.pt-BR.svg)](https://miro.com/app/board/uXjVE-txlGw=/?moveToWidget=3458764694538303855)

```
skills/<name>/SKILL.md     uma skill por pasta, com os scripts ao lado
skills/<name>/references/   texto de um só caso: o agente lê só nesse caso
adapters/claude/           o que só o Claude Code tem: os agentes de papel da team-ticket
AGENTS.md                  regras da esteira: o único arquivo a editar
CLAUDE.md                  uma linha que importa o AGENTS.md; --rules a importa em ~/.claude/CLAUDE.md
pipeline.env.example       modelo de configuração da máquina
install.sh                 instala no Claude Code, no Codex CLI, no Copilot CLI ou no OpenCode
docs/                      design, configuração, referência e os diagramas (images/)
docs/specs, lessons, adr   os registros dos tickets deste repositório
*.pt-BR.md                 o README e a referência em português: mude as duas línguas juntas
test/                      executor dos testes, testes da instalação e os cenários para outros modelos (models/)
.github/workflows/         a CI: test/run-all.sh em cada pull request e na main
```
