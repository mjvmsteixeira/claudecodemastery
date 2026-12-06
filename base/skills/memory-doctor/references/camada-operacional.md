# Camada operacional — auto-memory do Claude Code

A memória que o próprio Claude Code escreve e **carrega em todas as sessões**: uma pasta por projecto, com um `MEMORY.md` de índice e um ficheiro por facto.

Esteve fora do inventário desta skill até 2026-12-06. Uma corrida do doctor saía verde sem nunca ter olhado para ela, e o choque mais provável do setup (a mesma regra viva aqui e, numa versão antiga, numa conversa do MemPalace) ficava por detectar.

## Âmbito da auditoria (`--scope`)

| `--scope project` (default) | `--scope machine` |
|---|---|
| A pasta de memória **deste** projecto (resolução abaixo) | + contagem de pastas `memory/` da máquina, sem ler o conteúdo das outras |

## Contrato de âmbito

| Corpus | Responde a | **Nunca faz** |
|---|---|---|
| factos operacionais curtos: preferências, correcções, ponteiros para recursos externos | como devo trabalhar aqui | não guarda transcrições nem código; não é o registo de decisões (isso é a camada humana) nem o rationale (isso é o MemPalace) |

## Resolver a pasta

A pasta é indexada pelo **directório onde a sessão foi lançada**, que pode não ser a raiz git. Um repo numa subpasta do directório de trabalho tem a memória na pasta do pai. Procurar nos dois sítios e dizer qual existe:

```bash
enc() { printf '%s' "$1" | LC_ALL=en_US.UTF-8 sed 's/[^A-Za-z0-9]/-/g'; }
for d in "$PWD" "$PROJ_ROOT" "${CLAUDE_PROJECT_DIR:-}"; do
  [ -n "$d" ] || continue
  m="$HOME/.claude/projects/$(enc "$d")/memory"
  [ -d "$m" ] && echo "memória: $m ($(find "$m" -name '*.md' | wc -l | tr -d ' ') ficheiros)"
done
```

A codificação (cada carácter fora de `A-Za-z0-9` vira `-`) foi confirmada contra pastas reais a 2026-12-06, incluindo nomes com acentos. É comportamento do Claude Code e pode mudar: se nenhuma pasta aparecer, listar `~/.claude/projects/` e procurar pelo nome do projecto antes de reportar ausência.

Se não existir pasta nenhuma: **INFO: camada operacional ausente**. Não é defeito; quer dizer que nunca se guardou nada neste projecto.

## Auditoria da camada

- **Índice e ficheiros concordam?** Cada linha do `MEMORY.md` aponta para um ficheiro que existe, e cada ficheiro da pasta tem linha no índice. Um ficheiro fora do índice nunca é carregado; uma linha órfã promete o que não existe. → **WARN**.
- **Invasão de âmbito.** Ficheiros com blocos longos de código, transcrições coladas ou output de ferramentas → **WARN: a auto-memory está a fazer de MemPalace ou de repo**. Sinal barato: ficheiros acima de ~80 linhas.
- **Decisões oficiais guardadas só aqui.** Uma memória `project` que regista «decidimos X» sem contrapartida no registo ADR ou em `docs/` → **INFO: promover a camada humana**. A auto-memory não é citável.
- **Cautelas sem data nem razão.** Uma memória que proíbe ou limita algo sem dizer porquê não se consegue rever. → **INFO**, listar para o utilizador confirmar se ainda vale.
- **Memórias revogadas.** Anotar as que trazem marcador de revogação no corpo (`OBSOLETA`, `SUBSTITUÍDA`, `revogad`) e as que se contradizem entre si. São a entrada da colisão **C8** do árbitro.

O agente desta camada devolve ao árbitro a lista `nome · tipo · descrição · data de modificação` das memórias em âmbito. É com ela que o árbitro avalia a C8.

## O que esta camada nunca faz

- Apagar ou reescrever memórias. Nomeia o ficheiro e o que está errado; quem edita é o utilizador ou a sessão que ele dirige.
- Ler pastas de memória de outros projectos em `--scope project`.
