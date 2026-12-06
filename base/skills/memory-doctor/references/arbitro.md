# Árbitro — colisões entre camadas

O árbitro é o único agente que **não audita nenhuma ferramenta**. Audita o **espaço entre elas**: onde duas camadas reclamam o mesmo terreno, o agente fica sem forma de arbitrar e a memória torna-se contraditória.

**Read-only.** Cada colisão tem uma remediação **nomeada**, nunca executada aqui — a execução é a Fase 4 (`--apply`).

**Regra anti-falso-verde:** uma colisão que não pode ser avaliada (porque a camada está ausente) reporta-se como **"não avaliável — camada X ausente"**. Nunca como "sem colisão".

---

## C1 · Mandatos concorrentes no CLAUDE.md — **CRIT**

Dois "consulta-me primeiro" a competir. O MemPalace diz *"procura na memória antes de responder sobre trabalho passado"*; o Graphify diz *"prefere o índice estrutural a grep e a ler ficheiros"*. O agente não tem como arbitrar.

**Deteção:**
```bash
for f in ./CLAUDE.md ~/.claude/CLAUDE.md; do
  [ -f "$f" ] || continue
  echo "── $f"
  grep -niE 'graphify|mempalace|antes de responder|consulta.*primeiro|prefer.*query' "$f" | head
done
```

**Remediação:** `graphify claude uninstall` (remove a secção que ele escreveu) + escrever **uma única** regra de encaminhamento nossa (Fase 3, `references/routing-rule.md`). Nunca deixar dois instaladores escreverem o CLAUDE.md.

**Validação de resolução de rota (obrigatória — não basta o contrato de âmbito).** O árbitro valida que as camadas são disjuntas, mas isso não garante que os *verbos* que a regra recomenda **existam** na ferramenta instalada.

Historicamente o buraco funcionou nos dois sentidos, e o segundo é o pior: primeiro entraram verbos por confirmar no bloco; depois, ao "corrigir", **retiraram-se verbos que existiam** (`query`/`affected`) com base numa afirmação de versão nunca testada. Verificado a 2026-08-01 na v0.9.32: existem ambos.

```bash
# Derivar a lista real do binário — nunca escrever a lista aqui.
# `while read`, não `for v in $VAR`: em zsh o `for` não faz word-splitting e o
# check passa sempre (verificado).
graphify --version 2>/dev/null
REAL=$(graphify --help 2>&1 | grep -oE '^[[:space:]]{2,4}[a-z][a-z-]+' | tr -d ' ' | sort -u)
printf '%s\n' "$REAL" | tr '\n' ' '; echo

# Confrontar com os verbos que a regra proposta cita (extraídos dela, não fixos):
#   ver routing-rule.md §"Verificação de resolução"
```

Uma rota que não resolve reporta-se como colisão **detectada** (o CLAUDE.md ficaria com uma instrução impossível de cumprir), nunca como limpa.

---

## C2 · PreToolUse hook sobre `Read`/`Glob` — **CRIT**

`graphify claude install` instala, verbatim do `--help`: *"write graphify section to CLAUDE.md **+ PreToolUse hook**"*. Esse hook dispara **antes de cada `Read` e `Glob`** — caminho quente, com custo de latência a cada leitura de ficheiro, num agente que já tem hooks de auto-save do MemPalace.

**Deteção:**
```bash
grep -rniE 'graphify' ~/.claude/settings.json ./.claude/settings.json 2>/dev/null | grep -i 'pretooluse\|hook'
jq -r '.hooks.PreToolUse[]?.matcher // empty' ~/.claude/settings.json 2>/dev/null | grep -iE 'read|glob'
```

**Remediação:** `graphify claude uninstall`.

**Nota de contraste:** o nosso `pre-tool-memory-scope.sh` (Fase 4) intercepta **`Bash`**, não `Read`/`Glob` — deny-list estreita, frequência baixa, zero custo no caminho quente. É essa a diferença que o torna defensável.

---

## C3 · Sobreposição de corpus — mining em `--mode projects` — **CRIT**

`mempalace mine` tem **default `--mode projects`** (verificado no `--help`): por omissão indexa **código**. O mesmo código fica em dois índices com semânticas de retrieval diferentes (embeddings vs AST), e o agente não sabe qual é autoritativo.

**Deteção:**
```bash
mempalace mine --help 2>&1 | grep -A2 'mode'          # confirmar o default do CLI
find . -name '.mempalace' -maxdepth 2 2>/dev/null      # palace de projecto
```
E, para inspeccionar wings/rooms, chamar o tool MCP **`mempalace_status`** (não é um binário — é MCP; fallback CLI `mempalace status`).

Sinal forte: wings com nomes de directórios de código, ou drawers cujo corpus é `.py`/`.ts`/`.go`.

**Remediação:** minerar **sempre** com `--mode convos`. O código pertence ao Graphify (`extract --code-only`). Se já houver código indexado, reportar — a limpeza é decisão do utilizador (fora de âmbito da skill).

---

## C4 · Ambições episódicas do Graphify — **CRIT**

`save-result` e `reflect` são **memória episódica** dentro da camada estrutural. Dois sistemas a registar independentemente "o que funcionou" produzem memória contraditória sem árbitro.

**Deteção:**
```bash
ls graphify-out/memory/ 2>/dev/null
ls graphify-out/reflections/LESSONS.md 2>/dev/null
ls .graphify_learning.json .graphify_analysis.json .graphify_labels.json 2>/dev/null
```

**Remediação:** não usar `reflect` nem `save-result`; apagar o overlay se existir. O episódico é do MemPalace. Bloqueado pelo hook da Fase 4.

---

## C5 · Orçamento de tools — **WARN**

A selecção de ferramentas degrada-se com a quantidade — é um custo real e mensurável, não teórico. O número conta-se na sessão e nunca se assume: o MemPalace expunha 30 tools em 3.5.0 e **47** em 3.12.0 (medido a 2026-12-06), e um limiar pensado para 30 passou a disparar em todas as corridas sem que nada tivesse piorado.

**Deteção:** contar as tools de memória disponíveis na sessão, somando **todos** os servidores de memória: `mempalace_*`, `graphify_*` e as «memórias não contratadas» que o fan-out listou. Comparar com `TOOL_BUDGET_WARN`. Reportar a contagem por servidor, para se ver de onde vem o peso.

**Remediação:** consumir a camada estrutural por **CLI** (`graphify affected`, `explain`, `path`, `query` — derivar sempre de `graphify --help`, nunca fixar por versão) em vez de MCP. Seria incoerente esta skill medir o bloat e depois agravá-lo — por isso o `graphify-mcp` está fora de âmbito.

---

## C6 · `.claudeignore` sem os artefactos do grafo — **WARN**

O `graph.json` é reescrito a cada commit (git hook post-commit). Se não estiver ignorado, **invalida a prompt cache** do Claude Code e pagas o re-upload a cada commit.

**Deteção:**
```bash
grep -qE 'graph\.json' .claudeignore 2>/dev/null && echo ok || echo "FALTA graph.json"
grep -qE 'graphify-out' .claudeignore 2>/dev/null && echo ok || echo "FALTA graphify-out/"
```

**Remediação:** acrescentar `graph.json` e `graphify-out/` ao `.claudeignore` (Fase 3, `--apply`).

---

## C7 · Âmbito global do Graphify — **WARN**

`global add` / `extract --global` fundem o grafo em `~/.graphify/global-graph.json`. A instalação deve ser **por-projecto** — um grafo global mistura corpus de projectos sem relação e dilui a precisão do `affected`.

**Deteção:**
```bash
ls ~/.graphify/global-graph.json 2>/dev/null && graphify global list 2>/dev/null
```

**Remediação:** `graphify global remove <tag>` (confirmado no `--help`; `graphify global list` mostra os tags registados).

> **Nota de verdade-base — e uma lição sobre ela.** O `graphify install` aceita `--platform <P>`. Existe **também** uma flag `--project` que **não aparece no `--help`** mas está no parser (`install.py:1904,1941`) — muda o alvo da escrita para `./.claude/CLAUDE.md`.
>
> Uma versão anterior desta nota afirmava que `--project` "não existe, verificado no `--help`". Estava errada: o `--help` é **documentação**, e a regra desta skill é derivar verdade-base do **código**. O erro foi cometido pela própria skill que o proíbe — fica aqui como lembrete.
>
> **Nenhuma das duas flags dá o âmbito por-projecto que queremos.** Esse obtém-se **não usando** `global add` nem `extract --global`, e mantendo o `graphify-out/` dentro do repositório.

---

## C8 · Regra revogada ou alterada ainda viva no MemPalace — **WARN**

A auto-memory guarda a versão **actual** de uma regra de trabalho e é carregada em todas as sessões. O MemPalace guarda as conversas onde a regra nasceu, incluindo as versões que entretanto foram corrigidas. Uma pesquisa no palácio devolve a versão antiga com o mesmo ar de autoridade, e o agente fica com duas instruções contraditórias sobre o mesmo assunto.

**Entrada:** a lista de memórias que o agente da camada operacional devolveu (`nome · tipo · descrição · data`). Interessam as de tipo `feedback` e `project`, e todas as que tragam marcador de revogação.

**Deteção.** Para cada memória em âmbito, pesquisar o palácio pelo assunto e ler o que vem:

```bash
# Uma pesquisa por memória, limitada aos wings do projecto e ao que é ANTERIOR à memória.
mempalace search "<descrição da memória>" --wing <wing> --before <data da memória> --results 5
```

Há colisão quando um drawer afirma, sobre o mesmo assunto, o contrário do que a memória diz hoje. O juízo é de leitura e é do árbitro; por isso a evidência são **as duas frases citadas**, com o nome da memória e o id do drawer. Sem as duas citações não se reporta `detectada`.

**Estados honestos desta colisão:**

- `detectada` — com as duas citações.
- `limpa (N memórias cruzadas)` — dizer sempre o N. Um «limpa» sem N não distingue «cruzei e não achei» de «não havia o que cruzar».
- `não avaliável` — camada operacional ou episódica ausente, zero memórias em âmbito, nenhum wing resolvido para o projecto, ou **a pesquisa devolve erro**. Uma pesquisa que falha não é uma pesquisa sem resultados: reportar o erro tal como veio.

**O marcador não chega.** Cruzar só as memórias marcadas `OBSOLETA`/`SUBSTITUÍDA` deixa quase tudo de fora: a prática é corrigir ou apagar a memória, sem a marcar (a 2026-12-06, 2 ficheiros com marcador em 68 pastas de memória). O marcador é um sinal forte quando existe; a deteção faz-se pelo assunto.

**Precedência:** para «como devo trabalhar aqui» vale a auto-memory. O MemPalace continua a ser a fonte do **porquê**, e a versão antiga que lá está é história, não instrução.

**Remediação:** nomear a memória e os drawers em conflito. Apagar ou anotar o drawer velho é decisão do utilizador (`mempalace_delete_drawer`, um a um). A skill não apaga drawers nem edita memórias.

---

## Colisão adicional a vigiar (não é das 8, mas é dívida real)

**Divergência de versão** entre o CLI e o plugin em cache (ex.: MemPalace **CLI 3.5.0 vs plugin 3.3.3**). Não é colisão de âmbito, é **upgrade pendente** — reportar em INFO e nunca actualizar sem confirmação.

---

## Saída do árbitro

Por colisão: `id`, `severidade` (CRIT/WARN/INFO), `estado` (`detectada` | `limpa` | `não avaliável — camada X ausente`), `evidência` (o output do comando), `remediação` (nomeada, não executada).
