#!/usr/bin/env bash
# pendentes-destino.sh — onde é que um pendente promovido se escreve neste projecto.
#
# Uso:  pendentes-destino.sh --cwd <dir>
# Saída (uma linha, exit 0):  <tipo><TAB><caminho absoluto>   ou   nenhum
# Tipos, por esta precedência: o primeiro que existir ganha.
#   declarado      o que o CLAUDE.md da raiz nomear a seguir a «registo de decisões» ou «backlog»
#   backlog        BACKLOG.md na raiz
#   decisoes       docs/decisions/ (directório)
#   design-review  design-review/00-registo.md
#   nenhum         nada disto, ou não há certeza
# Read-only: nunca cria nem escreve o destino nem o seu directório. Na dúvida, `nenhum`, nunca um palpite.
#
# O destino declarado só vale se tudo isto se cumprir (senão cai para a fonte seguinte, ou para `nenhum`):
#   - a palavra-chave e o caminho estão na MESMA linha do CLAUDE.md, com no máximo 80 bytes de texto corrido
#     entre os dois, sem pontuação de frase, parêntesis, travessão, barra nem outro caminho pelo meio.
#     Linhas dentro de blocos de código e palavras-chave dentro de crases não contam.
#   - o caminho vem entre crases (ou, sem crases, é a primeira palavra a seguir, com «/» ou terminada em .md),
#     só com [A-Za-z0-9_./-], relativo, sem «..» nem componentes «.», e existe.
#   - «backlog» exige ficheiro; «registo de decisões» aceita ficheiro ou directório.
#   - cai para a fonte seguinte (declaração morta, não perigosa): caminho que não existe, tipo errado,
#     vazio, forma que não é de caminho.
#   - dá `nenhum` (declaração perigosa; não se adivinha à volta dela): caminho absoluto, `..`, ou que, depois de
#     resolvidos os symlinks, sai do projecto — e duas linhas a declararem destinos diferentes.
# O projecto é o --cwd tal como está: não sobe até à raiz do git.
# Exit 2: argumentos em falta.
set -u
CWD=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    --cwd) [ "$#" -ge 2 ] || { echo "uso: pendentes-destino.sh --cwd <dir>" >&2; exit 2; }; CWD="$2"; shift 2;;
    *) echo "uso: pendentes-destino.sh --cwd <dir>" >&2; exit 2;;
  esac
done
[ -n "$CWD" ] || { echo "uso: pendentes-destino.sh --cwd <dir>" >&2; exit 2; }
nenhum() { [ -n "${1:-}" ] && echo "pendentes-destino: $1" >&2; echo nenhum; exit 0; }
[ -d "$CWD" ] || nenhum "o --cwd não é um directório"
ROOT="$(cd "$CWD" && pwd -P)" || nenhum "o --cwd não é acessível"

# Resolve para o caminho físico (directórios por pwd -P; ficheiros seguindo os symlinks). Vazio se não existe.
fisico() {
  local p="$1" n=0 t
  if [ -d "$p" ]; then (cd "$p" 2>/dev/null && pwd -P); return; fi
  [ -e "$p" ] || return 0
  while [ -L "$p" ] && [ "$n" -lt 20 ]; do
    t="$(readlink "$p")"
    case "$t" in /*) p="$t";; *) p="$(dirname "$p")/$t";; esac
    n=$((n+1))
  done
  [ -L "$p" ] && return 0
  if [ -d "$p" ]; then (cd "$p" 2>/dev/null && pwd -P); return; fi
  [ -f "$p" ] || return 0
  printf '%s/%s\n' "$(cd "$(dirname "$p")" 2>/dev/null && pwd -P)" "$(basename "$p")"
}

# aceitar <relativo> <ficheiro|qualquer> → imprime o caminho físico; exit 0 aceite, 1 ausente/tipo errado, 2 perigoso
aceitar() {
  local rel="$1" quer="$2" f
  [ -e "$ROOT/$rel" ] || return 1
  f="$(fisico "$ROOT/$rel")"
  [ -n "$f" ] || return 1
  case "$f" in "$ROOT"/*) ;; *) return 2;; esac
  [ "$f" != "$ROOT" ] || return 1
  if [ "$quer" = ficheiro ]; then [ -f "$f" ] || return 1; fi
  printf '%s\n' "$f"
}

emitir() { printf '%s\t%s\n' "$1" "$2"; exit 0; }

# 1. declarado no CLAUDE.md
if [ -f "$ROOT/CLAUDE.md" ] && [ -r "$ROOT/CLAUDE.md" ]; then
  LINHAS="$(LC_ALL=C awk '
    function crases(s,   n, i) { n = 0; for (i = 1; i <= length(s); i++) if (substr(s, i, 1) == "`") n++; return n }
    function gap_ok(g) {
      if (length(g) > 80) return 0
      if (g ~ /[()\[\];|\/!?.]/) return 0
      if (index(g, "—") || index(g, "–")) return 0
      return 1
    }
    { sub(/\r$/, "") }
    /^[ \t]*(```|~~~)/ { fence = !fence; next }
    fence { next }
    {
      s = tolower($0); off = 0; pos = 0
      while (match(s, /registo de decis(ões|oes)|registo adr|backlog/)) {
        p = off + RSTART
        if (crases(substr($0, 1, p - 1)) % 2 == 0) { pos = p; len = RLENGTH; break }
        off = off + RSTART + RLENGTH - 1; s = substr(s, RSTART + RLENGTH)
      }
      if (!pos) next
      kind = (substr($0, pos, len) ~ /^[Bb][Aa][Cc][Kk][Ll][Oo][Gg]$/) ? "ficheiro" : "qualquer"
      rest = substr($0, pos + len); cand = ""
      i = index(rest, "`")
      if (i > 0) {
        if (!gap_ok(substr(rest, 1, i - 1))) next
        r2 = substr(rest, i + 1); j = index(r2, "`")
        if (!j) next
        cand = substr(r2, 1, j - 1)
      } else {
        n = split(rest, w, /[ \t]+/); g = ""
        for (k = 1; k <= n; k++) {
          t = w[k]; if (t == "") continue
          u = t; gsub(/^\*+|[*.,;:]+$/, "", u)
          if (u ~ /^[A-Za-z0-9_.\/-]+$/ && (u ~ /\// || u ~ /\.md$/)) {
            if (gap_ok(g)) cand = u
            break
          }
          g = g " " t
        }
      }
      if (cand == "") next
      print kind "\t" cand
    }' "$ROOT/CLAUDE.md")"
  UNICO=""
  while IFS="$(printf '\t')" read -r kind cand; do
    [ -n "$kind" ] || continue
    case "$cand" in /*|~*) nenhum "CLAUDE.md nomeia um caminho absoluto";; esac
    case "$cand" in *[!A-Za-z0-9_./-]*) continue;; esac
    rel="${cand#./}"; rel="${rel%/}"
    [ -n "$rel" ] || continue
    case "/$rel/" in *//*|*/./*) continue;; */../*) nenhum "CLAUDE.md nomeia um caminho com «..»";; esac
    f="$(aceitar "$rel" "$kind")"; rc=$?
    [ "$rc" = 2 ] && nenhum "CLAUDE.md nomeia um caminho que sai do projecto"
    [ "$rc" = 0 ] || continue
    if [ -z "$UNICO" ]; then UNICO="$f"
    elif [ "$UNICO" != "$f" ]; then nenhum "CLAUDE.md declara dois destinos diferentes"
    fi
  done <<EOT
$LINHAS
EOT
  [ -z "$UNICO" ] || emitir declarado "$UNICO"
fi

# 2. 3. 4. fontes por convenção
f="$(aceitar BACKLOG.md ficheiro)"; rc=$?
[ "$rc" = 2 ] && nenhum "BACKLOG.md sai do projecto"
[ "$rc" = 0 ] && emitir backlog "$f"
if [ -d "$ROOT/docs/decisions" ]; then
  f="$(aceitar docs/decisions qualquer)"; rc=$?
  [ "$rc" = 2 ] && nenhum "docs/decisions sai do projecto"
  [ "$rc" = 0 ] && [ -d "$f" ] && emitir decisoes "$f"
fi
f="$(aceitar design-review/00-registo.md ficheiro)"; rc=$?
[ "$rc" = 2 ] && nenhum "design-review/00-registo.md sai do projecto"
[ "$rc" = 0 ] && emitir design-review "$f"
nenhum
