# Usar um script BM25 em memória (SQLite FTS5) para achar decisões e lições

Status: accepted
Date: 2026-12-30
Ticket: https://github.com/yanlobianchi/agentic-dev-pipeline/issues/16

## Context
Antes de propor, a spec precisa achar as decisões e as lições que já existem. A fonte fica no git: `docs/specs/`, `docs/lessons/` e `docs/adr/`.
A solução deve gastar menos tokens ou aumentar o acerto. Ela deve funcionar em Claude, Codex e Copilot, e não envia texto a terceiros.

Medição de 2026-12-30: 15 perguntas, com a resposta esperada escrita antes. 11 têm resposta, 5 delas em português.
"Acerto" é o documento certo nos 3 primeiros, com as palavras da pergunta traduzidas para inglês, o idioma dos documentos.
- 22 documentos (123 KB): 14 specs, 6 arquivos de lições, `docs/design.md` e `docs/configuration.md`.
- 69 documentos: os 22 e os arquivos `.md` de `skills/`, `adapters/` e da raiz (`README.md`). 400 documentos: os 69 e textos públicos de outros projetos.

As perguntas e os resultados brutos não estão no repositório.

| Opção | Acerto, 22 → 69 documentos | Tokens da busca / com a leitura (22) | Preparo |
|---|---|---|---|
| **BM25 em memória** | 11 → 9 de 11 | 248 / 2328 | um script; menos de 1 s por busca |
| `git grep`, todas as linhas | 10 → 8 de 11 | 7748 / 10914 | nenhum |
| `git grep`, só os 3 melhores arquivos | 10 → 8 de 11 | 62 / 3229 | um script |
| Embeddings `multilingual-e5-small` | 10 → 6 de 11 | 243 / 3281 | modelo de 470 MB; até 90 s para indexar |
| `basic-memory` (MCP), só texto | 10 de 11 | 167 / 1745 | 413 MB em cada máquina |
| `qmd` (MCP), só texto | 5 de 11 | 149 / 1206 | 936 MB, sem os modelos |
| `codebase-memory` (MCP) | 9 de 11 | 354 / 3445 | índice em 1,6 s |

Saíram:
- Embeddings: menos acerto, com um modelo para manter.
- `codebase-memory` e `qmd`: sem reindexar, não mostram um documento novo e ainda mostram um apagado.
- `server-memory` (MCP oficial): guarda os dados em um `memory.jsonl` próprio, não nos documentos do git.

## Options
| Criterion | A. `git grep`, todas as linhas | B. BM25 em memória | C. `basic-memory` |
|---|---|---|---|
| Size | o acerto cai para 7 de 11 com 400 documentos (medição) | 8 de 11 com 400 documentos, com 251 tokens por busca (medição) | não medido com mais de 22 documentos (medição) |
| Cost | 10914 tokens por pergunta (medição); nenhum código novo (`skills/spec-ticket/references/decision.md`) | 2328 tokens por pergunta (medição); cerca de 20 linhas, um teste e Python 3 com FTS5 (protótipo) | 1745 tokens por pergunta; instalação e registro em cada agente; por padrão, muda os arquivos `.md` (medição) |
| Team | nada para manter (`docs/design.md`, "Decisions") | um script para uma pessoa (`docs/adr/context.md`) | uma versão e um índice em cada máquina (medição) |

No difference: Criticality, Business.

## Decision
We will usar a opção B: um script lê os documentos da branch base, monta o índice em memória a cada busca e mostra os 3 melhores caminhos com um trecho.
Decided by: tamanho e custo. B teve o maior acerto e, entre as opções sem servidor, o menor gasto com a leitura.
`basic-memory` e `qmd` gastaram menos tokens, mas acertaram menos e exigem instalação.
A diferença para o `git grep` e para o `basic-memory` é de uma pergunta. Ela é uma evidência, não uma estatística.

## Consequences
- **Idioma da busca.** As palavras em inglês da medição vieram de quem já conhecia os documentos. Com a pergunta original, B cai para 8 de 11 (22 documentos) e 6 de 11 (69).
  A skill deve mandar o agente buscar com palavras no idioma dos documentos. Com documentos em dois idiomas, ele usa os dois.
- **Python 3 com FTS5.** As skills passam a precisar dele em cada spec. Hoje só os testes e o hook opcional `block-production-hosts.py` executam Python.
  Sem Python 3 ou sem FTS5, o script avisa, e o agente usa `git grep`.
- **Um resultado não prova que a resposta existe.** B trouxe documentos para as 4 perguntas sem resposta. O agente abre o documento antes de afirmar algo.
- **O que o script lê.** `docs/specs/`, `docs/lessons/`, `docs/adr/` e `docs/design.md`. Sem o `design.md`, o acerto com a pergunta original cai de 8 para 6 de 11.
- **Sem índice em disco.** Nada fica velho: a busca só precisa de um `git fetch` antes.
- **Sem contrato MCP.** A #17 deixa de ser necessária. Buscar é o script. Gravar é o commit da spec, da lição ou do ADR.
- A #18 faz o script, o teste, o comando na `spec-ticket` e a prova com agentes sem contexto. Ela também atualiza a seção "Decisions" de `docs/design.md`.

Revisit when: o script lê 400 arquivos (na medição, 8 de 11), ou duas lições registram uma decisão que existia e a busca não achou.
