#!/usr/bin/env bash
# pendentes-scan.sh — resolve as pastas de transcrições de um projecto e extrai o texto das sessões.
#
# Uso:  pendentes-scan.sh --cwd <dir> [--exclude-session <id>] [--projects-root <dir>] [--list-folders]
# Pastas: o cwd e cada directório com .git abaixo dele (nunca os ancestrais), mais `archived/`.
#   Nome da pasta de transcrições = caminho absoluto com cada carácter fora de [A-Za-z0-9] -> '-'.
# Saída: uma linha TSV por mensagem com texto: sessão, tipo, timestamp, texto (quebras como " ⏎ ").
#   Sessões com menos de 2 mensagens com texto são descartadas. Sessão = basename sem .jsonl.
#   --list-folders imprime só as pastas resolvidas. Sem pastas: stdout vazio, nota em stderr, exit 0.
# --projects-root existe só para os testes (default ~/.claude/projects).
set -uo pipefail

CWD="" EXCLUDE="" ROOT="$HOME/.claude/projects" LIST=0
while [ $# -gt 0 ]; do
  case "$1" in
    --cwd) CWD="${2:-}"; shift 2 ;;
    --exclude-session) EXCLUDE="${2:-}"; shift 2 ;;
    --projects-root) ROOT="${2:-}"; shift 2 ;;
    --list-folders) LIST=1; shift ;;
    *) echo "pendentes-scan: argumento desconhecido: $1" >&2; exit 2 ;;
  esac
done
[ -n "$CWD" ] && [ -d "$CWD" ] || { echo "pendentes-scan: --cwd inválido" >&2; exit 2; }
CWD="$(cd "$CWD" && pwd -P)"

enc() { printf '%s' "$1" | sed 's/[^A-Za-z0-9]/-/g'; }

DIRS="$CWD"
while IFS= read -r g; do
  [ -n "$g" ] && DIRS="$DIRS
$(dirname "$g")"
done < <(find "$CWD" -type d -name .git -not -path '*/node_modules/*' 2>/dev/null)

FOLDERS=""
while IFS= read -r d; do
  f="$ROOT/$(enc "$d")"
  [ -d "$f" ] && FOLDERS="$FOLDERS$f
"
done < <(printf '%s\n' "$DIRS" | sort -u)

if [ -z "$FOLDERS" ]; then
  echo "pendentes-scan: nenhuma pasta de transcrições para $CWD em $ROOT" >&2
  exit 0
fi

if [ "$LIST" = 1 ]; then printf '%s' "$FOLDERS"; exit 0; fi

JQ='select(.type=="user" or .type=="assistant")
  | {t: .type, ts: (.timestamp // ""),
     txt: (.message.content
           | if type=="string" then .
             elif type=="array" then (map(select(.type=="text") | .text) | join("\n"))
             else "" end)}
  | select((.txt|length) > 0)
  | "\(.t)\t\(.ts)\t\(.txt | gsub("[\n\t]"; " ⏎ "))"'

printf '%s' "$FOLDERS" | while IFS= read -r f; do
  for file in "$f"/*.jsonl "$f"/archived/*.jsonl; do
    [ -f "$file" ] || continue
    sid="$(basename "$file" .jsonl)"
    [ -n "$EXCLUDE" ] && [ "$sid" = "$EXCLUDE" ] && continue
    lines="$(jq -R -r "fromjson? | $JQ" "$file" 2>/dev/null)"
    [ -n "$lines" ] || continue
    [ "$(printf '%s\n' "$lines" | wc -l | tr -d ' ')" -ge 2 ] || continue
    printf '%s\n' "$lines" | sed "s/^/$sid	/"
  done
done
exit 0
