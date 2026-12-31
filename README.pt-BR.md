# agentic-dev-pipeline

[![tests](https://github.com/yanlobianchi/agentic-dev-pipeline/actions/workflows/tests.yml/badge.svg?branch=main)](https://github.com/yanlobianchi/agentic-dev-pipeline/actions/workflows/tests.yml?query=branch%3Amain)

[English](README.md) | Português

Uma esteira de desenvolvimento, do ticket à release, para o [Claude Code](https://claude.com/claude-code),
com instalação também para o Codex CLI e o GitHub Copilot CLI:
uma skill por estação, do ticket (Jira ou GitHub Issues) à release com merge, e as
decisões que não exigem julgamento ficam em scripts de shell pequenos e testados.

Diga "work on PROJ-123" ou "work on #9" no Claude Code. A `dev-ticket` lê o estado do ticket
e chama a estação certa: spec, plano, implementação, self-review, devcheck,
QA ou ship. O devcheck é a revisão completa de um ticket antes do QA. Cada
estação tem um gate, uma regra de evidência e um critério de saída. Assim, o agente
constrói o que o ticket pede, prova que funciona e para onde uma pessoa precisa
decidir.

A esteira funciona em qualquer língua: ela conversa com você e escreve os relatórios
na língua que você pedir ou, sem pedido, na que você usar. Só os títulos e os rótulos
que os scripts leem continuam em inglês.

[![Fluxo do ticket em sete estações: spec-ticket, plan-ticket, implement-ticket ou team-ticket, self-review, devcheck, qa-ticket e ship-ticket, com dev-ticket na entrada e retro-ticket sob pedido. Para cada estação: o que faz, quando o ticket avança, o que uma pessoa decide e a entrega. Um bloqueador, um achado crítico ou um QA reprovado leva o ticket de volta ao plano.](docs/images/flow.pt-BR.svg)](https://miro.com/app/board/uXjVE-txlGw=/?moveToWidget=3458764694538245922)

Clique no diagrama para abrir no Miro ou veja o [SVG em tamanho cheio](docs/images/flow.pt-BR.svg).

## Por quê

Agentes de código tendem a se desviar do ticket, cada pessoa os conduz de um
jeito, o código gerado acumula dívida e os tokens são gastos em retrabalho.
A esteira responde a isso com práticas de engenharia com agentes guiada por spec:

- **Spec antes do código, com um gate.** Os critérios de aceite dizem como cada um é
  provado; nada é construído fora da spec aprovada.
- **Quem gera não é quem verifica.** Um verificador separado confere o trabalho
  com a spec; o devcheck usa uma única rubrica compartilhada.
- **Um contrato de PR.** O DevReport (intenção, prova, risco, foco da revisão, roteiro
  de QA) é o que o devcheck e o QA consomem.
- **Determinístico onde for possível.** Gates, conferência de versão, busca de credenciais
  e publicação de relatórios são scripts com saída de uma linha e códigos de saída,
  testados sem rede.
- **Regras sempre carregadas e curtas.** O `AGENTS.md` fica perto de 60 linhas; uma linha
  só entra depois de uma falha real.

Mais em [docs/design.md](docs/design.md).

## O que tem dentro

| Estação | Skill | O que faz |
|---|---|---|
| Entrada | [`dev-ticket`](skills/dev-ticket/SKILL.md) | Lê o status, os comentários e o handoff local; encaminha para a estação. |
| 1 | [`spec-ticket`](skills/spec-ticket/SKILL.md) | Causa raiz para bugs, opções pesquisadas para trabalho complexo, critérios de aceite testáveis. |
| 2 | [`plan-ticket`](skills/plan-ticket/SKILL.md) | Tarefas de cerca de um commit, cada uma com um teste e um comando que mostra o fim; a suposição mais arriscada vem primeiro. |
| 3 | [`implement-ticket`](skills/implement-ticket/SKILL.md) | Linha de base, TDD, evidência só de saída vista, commit e push por tarefa, busca de credenciais. |
| 3 | [`team-ticket`](skills/team-ticket/SKILL.md) | O mesmo com um agente por repositório, em paralelo; um coordenador revisa, faz os commits e responde às dúvidas de contrato. |
| 4 | [`self-review`](skills/self-review/SKILL.md) | Verificador separado confere a spec e o plano; abre os PRs e publica o DevReport. |
| 5 | [`devcheck`](skills/devcheck/SKILL.md) | Revisa os PRs, o impacto e a qualidade; faz o merge na branch de QA. |
| 5 | [`review-rubric`](skills/review-rubric/SKILL.md) | O que conta como achado, com quais fatos, e o que bloqueia. |
| 6 | [`qa-ticket`](skills/qa-ticket/SKILL.md) sobre [`qa-core`](skills/qa-core/SKILL.md) | Gate, roteiro de teste a partir do DevReport, conferência da versão implantada, massa de dados, execução, veredito, relatório com capturas de tela. O conhecimento de cada time fica em um [perfil](skills/qa-ticket/profiles/example.md). |
| 7 | [`ship-ticket`](skills/ship-ticket/SKILL.md) | Merges, releases de bibliotecas, atualização de dependências, status de concluído. |
| — | [`retro-ticket`](skills/retro-ticket/SKILL.md) | Sob pedido: transforma as lições registradas de um projeto em um PR aqui, com uma prova para cada mudança. Uma pessoa aprova. |
| — | [`git-conventions`](skills/git-conventions/SKILL.md) | Branches, Conventional Commits com a chave do ticket, rodapés BREAKING CHANGE / DOWNTIME / RECREATE, commit de rodapé da release. |
| — | [`ste-writing`](skills/ste-writing/SKILL.md) | Simplified Technical English para relatórios e comentários que pessoas leem. |

O QA roda em três modos: manual (pergunta antes de escrever no ticket), automático
(`--auto`, para um agente de chat ou uma fila de CI) e simulação (`DRY_RUN=1`, sem
nenhuma escrita). O QA automático e as capturas de tela no relatório são só para o Jira.

O ticket muda de status ao passar pelas estações:

[![Status do ticket: Backlog, Ready for Dev, In Progress, Peer Review, Ready for QA, QA, Ready for Release e Done. A dev-ticket leva o ticket de Backlog ou de Ready for Dev para In Progress. Sem QA manual, o ticket vai de Peer Review para Ready for Release. Um achado crítico em Peer Review ou uma reprovação em QA leva o ticket de volta para Ready for Dev.](docs/images/status.pt-BR.svg)](https://miro.com/app/board/uXjVE-txlGw=/?moveToWidget=3458764694538303854)

## Scripts

Cada script responde a uma pergunta com um conjunto fixo de saídas:

[![Oito perguntas, o script que responde a cada uma e a saída dele: preflight.sh, gate.sh, deployed-version.sh, check-devreport-qa.sh, scan-credentials.sh, profile.sh, lessons.sh e publish-report.sh.](docs/images/scripts.pt-BR.svg)](https://miro.com/app/board/uXjVE-txlGw=/?moveToWidget=3458764694538303856)

| Script | Saída |
|---|---|
| `qa-core/scripts/preflight.sh` | `OK` / `MISSING` / `SKIP` por ferramenta e acesso |
| `qa-core/scripts/gate.sh <KEY> [--auto]` | `GO` · `STOP <reason>` · `SEND_BACK <gaps>` · `LOCAL_ONLY <reason>` · `ERROR` |
| `qa-core/scripts/deployed-version.sh` | `DEPLOYED` · `OUT` · `NOT_CHECKED` para o commit do ticket no cluster de QA |
| `qa-core/scripts/send-back.sh` | comenta as lacunas e devolve o ticket para o desenvolvimento |
| `qa-core/scripts/publish-report.sh` | anexa as capturas de tela, publica o relatório de QA, ajusta a largura das imagens, move o ticket |
| `dev-ticket/scripts/tracker.sh` | uma única interface de ticket para Jira (REST) e GitHub Issues (`gh`): ler, assumir, comentar, mudar o status, ligar um PR ([contrato](skills/dev-ticket/references/tracker.md)) |
| `dev-ticket/scripts/lessons.sh` | confere as lições de um ticket e as registra em `docs/lessons/` do projeto: no PR do ticket ou em um PR pequeno depois do merge ([contrato](skills/dev-ticket/references/lessons.md)) |
| `retro-ticket/scripts/retro.sh` | as lições que nenhuma retro tratou e o PR conferido de uma retro neste repositório |
| `spec-ticket/scripts/memory.py <ref> <palavra>...` | as 3 decisões ou lições do projeto que mais combinam com as palavras, com um trecho |
| `qa-core/scripts/jira.sh` | funções para carregar com `source`: comentar, anexar, transições (Ready for QA → QA → destino), fila |
| `devcheck/scripts/githost.sh` | uma única interface de PR para GitHub (`gh`) e Bitbucket (REST) |
| `devcheck/scripts/scan-credentials.sh <base>` | possíveis credenciais no diff **e** no histórico da branch |
| `devcheck/scripts/check-devreport-qa.sh` | campos que faltam na seção de QA do DevReport |
| `devcheck/scripts/cleanup-worktrees.sh` | remove os worktrees de revisão cujas branches não existem mais |
| `qa-ticket/scripts/profile.sh <id> [--repo <clone>]` | o perfil de um ticket: branches, QA ligado ou desligado e os campos do time |
| `qa-ticket/hooks/block-production-hosts.py` | hook `PreToolUse`: as ferramentas de navegador nunca abrem a produção |
| `git-conventions/scripts/release-footer.sh` | o commit de rodapé da release, o último da branch de um serviço |

## Início rápido

Requisitos: Claude Code, Codex CLI ou Copilot CLI; `bash`, `git`, `jq`, `curl`; Python 3 com SQLite FTS5
para a busca de decisões (sem ele, `git grep`); `gh` para o GitHub,
`kubectl`, `psql` e `playwright-cli`
para o QA. Plugins recomendados: `superpowers`, `ponytail`; opcional:
`mattpocock-skills`.

```bash
git clone https://github.com/yanlobianchi/agentic-dev-pipeline.git
cd agentic-dev-pipeline
./install.sh --rules                    # Claude Code (padrão)
./install.sh --target codex --rules     # Codex CLI
./install.sh --target copilot --rules   # Copilot CLI
```

Cada execução instala um provedor e só mexe nas pastas dele:

| | Skills | Regras (`--rules`) | Agentes de papel |
|---|---|---|---|
| `claude` | `~/.claude/skills` | linha de importação em `~/.claude/CLAUDE.md` | `~/.claude/agents` |
| `codex` | `~/.agents/skills` | bloco em `~/.codex/AGENTS.md` | nenhum |
| `copilot` | `~/.copilot/skills` | bloco em `~/.copilot/copilot-instructions.md` | nenhum |

O Codex pode precisar do nome da skill: comece com `$dev-ticket PROJ-123`.
O alvo `copilot` foi testado só nas pastas e nos arquivos, não em uma sessão do
Copilot CLI.

Depois, preencha `~/.config/agentic-dev-pipeline/pipeline.env` (site do Jira,
nomes dos status, host do git, ambiente de QA) e coloque o seu token do Jira em
`~/.config/jira/credentials.env`. Todas as configurações estão descritas em
[docs/configuration.md](docs/configuration.md).

O `install.sh` cria links para as skills, então `git pull` as atualiza. Rode-o de novo quando um
pull adicionar ou mover uma skill ou um agente. No Codex e no Copilot, as regras são uma
cópia: rode-o de novo com `--rules` depois de cada pull. Ele é idempotente e nunca
substitui uma skill que não criou. `--uninstall` remove só o que ele
instalou para o alvo.

## Testes

```bash
test/run-all.sh
```

Roda todos os `*.test.sh` (`curl`, `kubectl` e `gh` falsos e repositórios git
descartáveis, sem rede) e as verificações estáticas das skills. Uma delas,
`test/coupling.sh`, falha quando o núcleo cita algo que só um provedor tem.

## Estrutura

As skills são as mesmas nos três agentes, e scripts as conectam ao
tracker, ao host do git e ao cluster de QA:

[![Arquitetura: o install.sh instala as skills e as regras do repositório no Claude Code, no Codex CLI e no Copilot CLI. As mesmas estações rodam nos três agentes, com a configuração do pipeline.env e do perfil do time. Elas usam tracker.sh para Jira e GitHub Issues, githost.sh para PRs do GitHub e do Bitbucket e deployed-version.sh para o cluster de QA no Kubernetes.](docs/images/architecture.pt-BR.svg)](https://miro.com/app/board/uXjVE-txlGw=/?moveToWidget=3458764694538303855)

```
skills/<name>/SKILL.md     uma skill por pasta, com os scripts ao lado
adapters/claude/           o que só o Claude Code tem: os agentes de papel da team-ticket
AGENTS.md                  regras da esteira: o único arquivo a editar
CLAUDE.md                  uma linha que importa o AGENTS.md; --rules a importa em ~/.claude/CLAUDE.md
pipeline.env.example       modelo de configuração da máquina
install.sh                 instala no Claude Code, no Codex CLI ou no Copilot CLI
docs/                      design, configuração e os diagramas do README (images/)
README.pt-BR.md            este arquivo, em português: mude os dois juntos
test/                      executor dos testes e testes da instalação
```

## Licença

[MIT](LICENSE)
