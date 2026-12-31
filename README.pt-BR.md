# agentic-dev-pipeline

[![tests](https://github.com/yanlobianchi/agentic-dev-pipeline/actions/workflows/tests.yml/badge.svg?branch=main)](https://github.com/yanlobianchi/agentic-dev-pipeline/actions/workflows/tests.yml?query=branch%3Amain)

[English](README.md) | Português

Uma esteira de desenvolvimento, do ticket à release, para o [Claude Code](https://claude.com/claude-code),
com instalação também para o Codex CLI, o GitHub Copilot CLI e o OpenCode. Agentes fazem o trabalho de
cada estação, da spec ao merge, e param onde uma pessoa precisa decidir.

![Gravação de um terminal com o Claude Code. Uma pessoa digita: work on #7. A skill dev-ticket lê o ticket e chama a spec-ticket. O agente mostra dois critérios de aceite e o design, pede a aprovação e para. A pessoa digita: approved. O agente salva a spec no ticket e em um commit, e chama a plan-ticket, a próxima estação.](docs/images/demo.gif)

Uma execução real, em um ticket inventado. Os tempos de espera foram cortados. [Como gravar de novo](docs/demo/record.py).

## Um ticket real, do início ao fim

Este repositório é desenvolvido com a própria esteira. No [ticket #15](https://github.com/yanlobianchi/agentic-dev-pipeline/issues/15) (em inglês),
a esteira ganhou uma regra: quando é caro voltar atrás em uma escolha de tecnologia, o agente
compara as opções com fatos e registra a decisão. "O dono" é o dono deste repositório.
Os registros da lista abaixo estão em inglês.

1. **Pedido.** [O issue](https://github.com/yanlobianchi/agentic-dev-pipeline/issues/15) pede cinco critérios e um registro de cada decisão.
2. **Spec.** [A spec](docs/specs/15.md#options-considered) compara três formas de fazer a comparação.
   **O dono decidiu**: fatos com fonte, sem notas. O dono também escolheu o arquivo
   que guarda o contexto de um projeto e [aprovou a spec](docs/specs/15.md#decision-log).
3. **Plano.** O plano é um arquivo de trabalho, por isso não é público.
   [A skill](skills/plan-ticket/SKILL.md) diz o que um plano precisa ter.
4. **Implementação.** [Os commits](https://github.com/yanlobianchi/agentic-dev-pipeline/pull/33/commits) têm a mudança e o teste dela.
   Nas primeiras rodadas que precisavam das instruções novas, o Codex não as abriu
   ([registro das decisões](docs/specs/15.md#decision-log)). Por isso,
   [um commit](https://github.com/yanlobianchi/agentic-dev-pipeline/commit/a729577) pôs a indicação delas em um ponto anterior.
5. **Self-review.** Um [agente separado](skills/self-review/SKILL.md) conferiu o trabalho com a spec
   ([DevReport](https://github.com/yanlobianchi/agentic-dev-pipeline/issues/15#issuecomment-8168890621)). Em uma subpasta, a busca nova
   não achava nada e não dava erro. [Um commit](https://github.com/yanlobianchi/agentic-dev-pipeline/commit/e8fc6f1) corrigiu a busca.
6. **Devcheck.** [A revisão](https://github.com/yanlobianchi/agentic-dev-pipeline/issues/15#issuecomment-8169143838) pediu mais rodadas, e uma falhou:
   o agente abriu um arquivo que um ticket normal não usa.
   [Um commit](https://github.com/yanlobianchi/agentic-dev-pipeline/commit/3eb0dfe) corrigiu o texto, e a segunda rodada da revisão aprovou.
7. **QA.** Não rodou. Este repositório não tem ambiente de QA, e
   [o perfil dele](.pipeline-profile.md) desliga o QA.
8. **Ship.** [O pull request](https://github.com/yanlobianchi/agentic-dev-pipeline/pull/33) entrou na `main`, e o issue está fechado.
   [Duas lições](docs/lessons/15.md) ficam no repositório para os próximos tickets.

Em outro ticket, o #16, o dono não aceitou a primeira proposta e escolheu outra forma de busca
([registro da decisão, em português](https://github.com/yanlobianchi/agentic-dev-pipeline/issues/16#issuecomment-8239491693)).

## Como funciona

O ticket fica no Jira ou no GitHub Issues, e cada estação tem a sua skill.
Diga "work on PROJ-123" ou "work on #9" no Claude Code. A `dev-ticket` lê o estado do ticket
e chama a estação certa: spec, plano, implementação, self-review, devcheck,
QA ou ship. O devcheck é a revisão completa de um ticket antes do QA. Cada
estação tem um gate, uma regra de evidência e um critério de saída. Assim, o agente
constrói o que o ticket pede, prova que funciona e para onde uma pessoa precisa
decidir.

[![Fluxo do ticket em sete estações: spec-ticket, plan-ticket, implement-ticket ou team-ticket, self-review, devcheck, qa-ticket e ship-ticket, com dev-ticket na entrada e retro-ticket sob pedido. Para cada estação: o que faz, quando o ticket avança, o que uma pessoa decide e a entrega. A spec começa com a busca das decisões e lições anteriores, e uma escolha cara de reverter ganha um ADR. Um bloqueador, um achado crítico ou um QA reprovado leva o ticket de volta ao plano.](docs/images/flow.pt-BR.svg)](https://miro.com/app/board/uXjVE-txlGw=/?moveToWidget=3458764694538245922)

Clique no diagrama para abrir no Miro ou veja o [SVG em tamanho cheio](docs/images/flow.pt-BR.svg).

A esteira funciona em qualquer língua: ela conversa com você e escreve os relatórios
na língua que você pedir ou, sem pedido, na que você usar. Só os títulos e os rótulos
que os scripts leem continuam em inglês.

## Limites conhecidos

- No #15, os testes com agentes são poucos e provam a regra nova só no Claude. Dois dos quatro
  cenários não rodaram de novo com o texto final. No Codex, com o único modelo testado, o agente
  comparou as opções e não registrou a decisão. Ninguém testou o Copilot
  ([devcheck, "Medium", em inglês](https://github.com/yanlobianchi/agentic-dev-pipeline/issues/15#issuecomment-8169143838)).
- No OpenCode, dois modelos gratuitos rodaram só `dev-ticket` e `spec-ticket`, com um ticket inventado. A
  proteção contra hosts de produção [não existe lá](docs/configuration.md#production-host-guard).
- Nenhum ticket deste repositório mostra a estação de QA ou o Jira: [o QA está desligado](.pipeline-profile.md),
  e os tickets são [issues do GitHub](https://github.com/yanlobianchi/agentic-dev-pipeline/issues?q=is%3Aissue).
- Uma única conta do GitHub publicou todos os registros do #15. A IA gerou toda a mudança
  ([DevReport, "Risk", em inglês](https://github.com/yanlobianchi/agentic-dev-pipeline/issues/15#issuecomment-8168890621)), e
  [o pull request](https://github.com/yanlobianchi/agentic-dev-pipeline/pull/33) não tem aprovação de uma segunda conta.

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
- **Regras sempre carregadas e curtas.** Uma linha nova só entra no `AGENTS.md` depois de uma
  falha real.

Mais em [docs/design.md](docs/design.md) (em inglês).

## Início rápido

Requisitos: Claude Code, Codex CLI, Copilot CLI ou OpenCode; `bash`, `git`, `jq`, `curl`; Python 3 com SQLite FTS5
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
./install.sh --target opencode --rules  # OpenCode, com o modelo que você escolher
```

Depois, preencha `~/.config/agentic-dev-pipeline/pipeline.env` (site do Jira,
nomes dos status, host do git, ambiente de QA) e coloque o seu token do Jira em
`~/.config/jira/credentials.env`. Todas as configurações estão descritas em
[docs/configuration.md](docs/configuration.md) (em inglês).

A [referência](docs/reference.pt-BR.md#alvos-de-instalação) diz o que cada alvo instala e como atualizar.

## Documentação

- [Referência](docs/reference.pt-BR.md): as estações, o status de um ticket, os scripts, os alvos de instalação e a estrutura.
- [Configuração](docs/configuration.md) (em inglês): cada configuração e o hook `block-production-hosts.py`, que mantém as ferramentas de navegador fora da produção.
- [Design](docs/design.md) (em inglês): os motivos da forma da esteira.
- [Specs](docs/specs), [lições](docs/lessons) e [decisões](docs/adr) dos tickets deste repositório, em inglês ou em português.

## Testes

```bash
test/run-all.sh
```

Roda todos os `*.test.sh` (`curl`, `kubectl` e `gh` falsos e repositórios git
descartáveis, sem rede) e as verificações estáticas das skills. Uma delas,
`test/coupling.sh`, falha quando o núcleo cita algo que só um provedor tem.
O GitHub Actions roda o mesmo comando em cada pull request e na `main`.

## Licença

[MIT](LICENSE)
