# Camada estrutural — Graphify

## Âmbito da auditoria (`--scope`)

Esta é a camada com âmbito natural **mais limpo**: o `graphify-out/graph.json` vive dentro do repo, logo "este projecto" é uma fronteira real.

| `--scope project` (default) | `--scope machine` |
|---|---|
| **Este** repo: existe grafo? frescura em commits, hooks git, `.claudeignore`, fidelidade ao âmbito (C4/C7) | + varredura de repos da máquina: quantos têm grafo, ordenados por commits nos últimos 90 dias |

**Não varrer `~/dev`, `~/Documents` nem o `$HOME` em `--scope project`.** A pergunta *"quantos dos meus 13 repos têm grafo?"* é legítima e valiosa — mas é uma pergunta de **inventário**, não de saúde deste projecto, e pertence a `machine`. Numa corrida real esta varredura produziu uma tabela de 10 repos alheios que afogou os achados accionáveis.

Em `machine`, ordenar por **actividade recente** (commits em 90 dias), não por nome: um repo dormente há seis meses não precisa de camada estrutural, e listá-lo como lacuna é ruído.

## Contrato de âmbito

| Corpus | Responde a | **Nunca faz** |
|---|---|---|
| código, SQL, Terraform — **só** `extract --code-only` / `update` | o que chama o quê, raio de impacto | não guarda decisões (`reflect`, `save-result`, learning overlay); não escreve no CLAUDE.md; nada `--global`; sem backend LLM |

## Pacote — guarda anti-typosquat

O pacote legítimo é **`graphifyy`** (expõe os binários `graphify` e `graphify-mcp`).
**`graphify` é um slot por reclamar no PyPI** (404 verificado em 2026-07-12) — alvo aberto de typosquat.
Instalar sempre `uv tool install graphifyy==<versão>`, pinado. Se `graphify` aparecer no PyPI: **alarme**.

**Um upgrade pinado perde os extras.** `uv tool install graphifyy==<versão>` reinstala só o pacote base e tira os extras que lá estavam (visto a 2026-12-06: o `tree-sitter-sql` desapareceu, e com ele a extracção de SQL, sem erro nenhum). Antes do upgrade, anotar os extras; no upgrade, repeti-los:

```bash
uv tool list --show-extras 2>/dev/null | grep -i '^graphifyy'    # o que está instalado, com extras
uv tool install 'graphifyy[sql,terraform]==<versão>'             # o upgrade leva-os consigo
```

Verificar pelo comportamento: um `graphify update .` num repo com `.sql` ou `.tf` tem de continuar a produzir nós desses ficheiros.

## Regra dura — o caminho determinístico é um flag path, não o default

A promessa "AST determinístico, offline, sem embeddings" **só se cumpre em dois comandos**:

| ✅ Determinístico (AST local, sem API key) | ❌ Puxa LLM + rede |
|---|---|
| `graphify extract --code-only` — "index code (local AST, no API key)" | `graphify extract --backend gemini\|kimi\|claude\|openai\|deepseek\|ollama` — extracção semântica |
| `graphify update <path>` — "re-extract code files (no LLM needed)" | `graphify label` / `cluster-only` — community naming por LLM |
| | `graphify add <url>` — fetch de rede |

**O default arrasta para LLM + rede.** Sair deste caminho destrói a premissa da camada. O árbitro **reporta** (WARN) quem sai; o hook **não bloqueia** (é escolha de custo, não violação de âmbito).

## Ambições episódicas — proibidas

Estes comandos são **memória episódica** e pertencem ao MemPalace. Bloqueados pelo hook:

- `graphify save-result --question Q --answer A --outcome useful|dead_end|corrected`
- `graphify reflect` → agrega em `graphify-out/reflections/LESSONS.md` (`--half-life-days 30`, `--min-corroboration 2`)
- Overlays `.graphify_learning.json`, `.graphify_analysis.json`, `.graphify_labels.json`

Dois sistemas a registar "o que funcionou" produzem memória contraditória sem árbitro.

## Integração — o que instalar e o que recusar

| ✅ | ❌ |
|---|---|
| `graphify hook install` — git hooks post-commit/post-checkout (determinístico, zero custo de API) | `graphify claude install` — *"write graphify section to CLAUDE.md + PreToolUse hook"* (verbatim do `--help`). É a colisão central. Remediação: `graphify claude uninstall`. |
| `.claudeignore` com `graph.json` + `graphify-out/` | `graphify global add` / `extract --global` → funde em `~/.graphify/global-graph.json`. Instalação é **por-projecto**. |
| Consumo por **CLI** (`affected`, `explain`, `path`, `query` — derivar de `graphify --help`, nunca fixar por versão) | `graphify-mcp` — +7 tools num orçamento já em 30. |

Sem `.claudeignore`, o `graph.json` reescrito a cada commit **invalida a prompt cache**.

## Consultas úteis (o âmbito da camada)

Derivar os verbos reais de `graphify --help` — **não assumir, e não fixar por versão**. A versão anterior desta secção dizia *"na v0.9.18 são estes; `query`/`affected` foram removidos"*, o que é falso: verificado na v0.9.32, existem ambos. Uma lista fixada por versão nasce a envelhecer, e esta envelheceu para o lado que retirava o verbo mais útil.

```bash
graphify affected "X"                       # travessia inversa: nós impactados por X
graphify explain "X"                        # nó + vizinhos: o que toca X
graphify path "A" "B"                       # caminho mais curto entre nós
graphify query "<pergunta>"                 # travessia BFS a partir de uma pergunta
```

Antes de recomendar qualquer um destes, confrontar com `graphify --help` da máquina — o procedimento está em [routing-rule.md](routing-rule.md#verificação-de-resolução--obrigatória-antes-de-escrever).

**Nota de método:** `graphify <verbo> --help` é um stub que remete para o help principal. Verificar flags contra o subcomando dá falso negativo; a fonte é o `graphify --help` completo.

## Levantamento (o caso de uso de auditoria)

```bash
graphify extract . --code-only              # AST puro. O caminho vem ANTES da opção:
                                            # `extract --code-only .` falha com «must specify a path to scan»
graphify extract --postgres "<DSN>"         # schema PostgreSQL vivo: tabelas, views, funções, FKs
graphify extract --cargo                    # deps crate→crate
graphify diagnose multigraph --json         # risco de colapso de arestas same-endpoint
```

Nota do `--help`: com `--postgres`, **detalhe ao nível de coluna não é representado no grafo**.

## Auditoria da camada

- `graph.json` existe? É mais velho que o último commit (`GRAPH_STALE_DAYS`)? → **WARN: grafo stale**; remediar com `graphify update .` (sem LLM).
- Os git hooks estão instalados? `graphify hook status`.
- **O grafo tem só código?** Contar os nós por tipo; `document`, `paper` ou `image` → **WARN: corpus fora do contrato** (sobrepõe-se à camada humana).

  ```bash
  jq -r '[.nodes[] | (.file_type // "?")] | group_by(.) | map("\(.[0]): \(length)") | join(", ")' graphify-out/graph.json
  ```

  Medir pelos nós, não pela chave `code_only` do `graphify-out/.graphify_build_state.json`: verificado a 2026-12-06 (v0.9.127), a chave ficou `false` depois de um `extract . --code-only` que deixou o grafo só com código.

  **O `--code-only` não limpa um grafo que já tem documentação.** O `extract` junta ao `graph.json` existente: re-extrai o código e mantém os nós de documentação de uma extracção anterior, com ou sem `--force` (verificado: 1426 nós `document` antes e depois). Para os retirar, reconstrói-se a partir de um grafo vazio, guardando o actual:

  ```bash
  cp graphify-out/graph.json graphify-out/graph.pre-code-only-$(date +%Y%m%d).json
  rm graphify-out/graph.json
  graphify extract . --code-only
  graphify cluster-only . --no-label        # regenera o GRAPH_REPORT.md sem LLM
  ```

  Sem `--no-label`, o `cluster-only` chama um LLM para dar nome às comunidades. Com ele, os nomes ficam «Community N». O `graphify update .` que os git hooks correm não volta a trazer documentação (verificado na mesma data).
- `.claudeignore` cobre `graph.json` e `graphify-out/`? → senão **WARN: prompt cache invalidada a cada commit**.
- Existe `~/.graphify/global-graph.json`? → **WARN: âmbito global** (devia ser por-projecto).
- Existe `graphify-out/memory/` ou `reflections/LESSONS.md`? → **CRIT: ambição episódica activa** (invade o MemPalace).
- Existe secção graphify no CLAUDE.md ou PreToolUse hook do graphify? → **CRIT: mandato concorrente** (correr `graphify claude uninstall`).

## Se a camada estiver ausente

Reportar o trade-off, não silêncio: *"sem Graphify, perguntas de estrutura/impacto caem em grep e leitura de ficheiros — mais tokens, menos precisão. Custo de instalar: `uv tool install graphifyy==<ver>` + `graphify extract . --code-only` (offline, sem API key)."*
