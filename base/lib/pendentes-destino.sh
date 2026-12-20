#!/usr/bin/env bash
# pendentes-destino.sh — onde é que um pendente promovido se escreve neste projecto.
#
# Uso:  pendentes-destino.sh --cwd <dir> [--todos]
# Saída (uma linha, exit 0):  <tipo><TAB><caminho absoluto><TAB><raiz do repositório>[<TAB><linha do CLAUDE.md>]   ou   nenhum
# A quarta coluna só existe no tipo `declarado`: é a linha do CLAUDE.md que justificou o destino. O grep não sabe ler
# prosa («sem backlog, ver X», «nunca em X» passam por declaração); quem escreve tem de mostrar essa linha e a raiz
# ao utilizador antes de escrever. Se a linha passa de 240 bytes, a coluna é uma janela centrada na palavra-chave e
# no caminho, com «...» onde corta e sem partir caracteres UTF-8. Tipos, por esta precedência (o primeiro que existir ganha):
#   declarado      o que o CLAUDE.md da raiz nomear a seguir a «registo de decisões» ou «backlog»
#   backlog        BACKLOG.md na raiz
#   decisoes       docs/decisions/ (directório)
#   design-review  design-review/00-registo.md
#   nenhum         nada disto, ou não há certeza
# --todos: imprime todas as fontes que existem, uma por linha e pela mesma precedência, no mesmo formato de colunas.
# A primeira linha é sempre a saída sem a flag; `nenhum` continua a ser `nenhum`. Serve a quem recusa a primeira fonte
# (um pendente que não é decisão não vai para `decisoes`) e precisa da seguinte. Não escolhe: lista. Uma fonte
# seguinte perigosa ou repetida salta-se; a declaração recusada continua a dar `nenhum`, como sem a flag.
# Read-only: nunca cria nem escreve o destino nem o seu directório. Na dúvida, `nenhum`, nunca um palpite.
#
# Raiz: o --cwd; se não tem destino, os subdirectórios com .git (directório) imediatamente abaixo; nunca sobe. Um .git
# ficheiro (worktree) não conta; dois repositórios com destino, ou um perigoso, dão `nenhum`.
#
# O destino declarado, extraído do CLAUDE.md da raiz:
#   - palavra-chave e caminho na MESMA linha, com no máximo 80 bytes de texto corrido entre os dois, sem pontuação de
#     frase, parêntesis, parêntesis rectos, travessão, barra nem outro caminho pelo meio. Contam-se fora de blocos de
#     código (cercas de 3+ crases ou tis, também em citações), de comentários HTML e de crases.
#   - o caminho vem entre crases (ou, sem crases, é a primeira palavra a seguir, com «/» ou terminada em .md).
#   - cai para a fonte seguinte só a declaração que aponta para o que não existe.
#   - dá `nenhum` tudo o resto que não se consegue honrar: forma que não é de caminho (espaços, glob, link markdown,
#     «//», crases vazias ou sem fecho), caminho absoluto, `..`, que sai do projecto (symlinks resolvidos), a raiz,
#     um directório onde se pede ficheiro, alvo que não é .md nem directório, alvo em .git, .env* ou o CLAUDE.md,
#     duas palavras-chave com caminho na mesma linha, e duas linhas com destinos diferentes.
# Exit 2: argumentos em falta.
set -u
CWD=""; TODOS=0
while [ "$#" -gt 0 ]; do
  case "$1" in
    --cwd) [ "$#" -ge 2 ] || { echo "uso: pendentes-destino.sh --cwd <dir> [--todos]" >&2; exit 2; }; CWD="$2"; shift 2;;
    --todos) TODOS=1; shift;;
    *) echo "uso: pendentes-destino.sh --cwd <dir> [--todos]" >&2; exit 2;;
  esac
done
[ -n "$CWD" ] || { echo "uso: pendentes-destino.sh --cwd <dir> [--todos]" >&2; exit 2; }
nenhum() { [ -n "${1:-}" ] && echo "pendentes-destino: $1" >&2; echo nenhum; exit 0; }
[ -d "$CWD" ] || nenhum "o --cwd não é um directório"
CWDF="$(cd -P "$CWD" 2>/dev/null && pwd -P)" || nenhum "o --cwd não é acessível"

descobrir() {
  local ROOT="$1" f rc kind cand linha rel UNICO="" LINHA_U="" LINHAS EMITIDOS="" VISTOS=""
  # Resolve para o caminho físico (directórios por pwd -P; ficheiros seguindo os symlinks). Vazio se não existe.
  fisico() {
    local p="$1" n=0 t
    if [ -d "$p" ]; then (cd -P "$p" 2>/dev/null && pwd -P); return; fi
    [ -e "$p" ] || return 0
    while [ -L "$p" ] && [ "$n" -lt 20 ]; do
      t="$(readlink "$p")"
      case "$t" in /*) p="$t";; *) p="$(dirname "$p")/$t";; esac
      n=$((n+1))
    done
    [ -L "$p" ] && return 0
    if [ -d "$p" ]; then (cd -P "$p" 2>/dev/null && pwd -P); return; fi
    [ -f "$p" ] || return 0
    printf '%s/%s\n' "$(cd -P "$(dirname "$p")" 2>/dev/null && pwd -P)" "$(basename "$p")"
  }
  # recusado <caminho relativo em minúsculas>: .git, .env* e CLAUDE.md nunca são destino
  recusado() { case "/$1/" in */.git/*|*/.env*|*/claude.md/) return 0;; esac; return 1; }
  minusculas() { printf '%s' "$1" | LC_ALL=C tr '[:upper:]' '[:lower:]'; }
  # aceitar <relativo> <ficheiro|qualquer> → imprime o caminho físico.
  # exit 0 aceite · 1 não existe · 2 perigoso ou recusado · 3 existe mas o tipo não serve
  aceitar() {
    local rel="$1" quer="$2" f
    recusado "$(minusculas "$rel")" && return 2
    [ -e "$ROOT/$rel" ] || return 1
    f="$(fisico "$ROOT/$rel")"
    [ -n "$f" ] || return 1
    case "$f" in "$ROOT"/*) ;; *) return 2;; esac
    recusado "$(minusculas "${f#"$ROOT"/}")" && return 2
    [ -e "$ROOT/CLAUDE.md" ] && [ "$f" -ef "$ROOT/CLAUDE.md" ] && return 2
    if [ -f "$f" ]; then case "$(minusculas "$f")" in *.md) ;; *) return 2;; esac
    elif [ ! -d "$f" ]; then return 3; fi
    if [ "$quer" = ficheiro ] && [ ! -f "$f" ]; then return 3; fi
    printf '%s\n' "$f"
  }
  parar() { echo "pendentes-destino: $1" >&2; exit 4; }
  # Sem --todos, a primeira fonte sai e acaba. Com --todos acumula (sem repetir o mesmo caminho) e segue para a seguinte.
  emitir() {
    local l
    case "$VISTOS" in *"
$2
"*) return 0;; esac
    l="$(printf '%s\t%s\t%s' "$1" "$2" "$ROOT"; [ -n "${3:-}" ] && printf '\t%s' "$3")"
    if [ "$TODOS" = 1 ]; then EMITIDOS="${EMITIDOS:+$EMITIDOS
}$l"; VISTOS="$VISTOS
$2
"; return 0; fi
    echo "$l"; exit 0
  }
  # perigo_seguinte: uma fonte por convenção perigosa. Com --todos e algo já emitido, salta-se (a primeira linha não muda).
  perigo_seguinte() { if [ -n "$EMITIDOS" ]; then return 0; fi; parar "$1"; }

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
      # recorta a linha a 240 bytes à volta de [a, b], sem partir caracteres UTF-8, com «...» onde corta
      function janela(L, a, b,   n, ctx, s, e, r) {
        n = length(L)
        if (n <= 240) r = L
        else {
          ctx = int((240 - (b - a)) / 2); if (ctx < 0) ctx = 0
          s = a - ctx; e = b + ctx
          if (s < 1) { e += 1 - s; s = 1 }
          if (e > n) { s -= e - n; e = n; if (s < 1) s = 1 }
          while (s < a && substr(L, s, 1) ~ /[\200-\277]/) s++
          while (e < n && substr(L, e + 1, 1) ~ /[\200-\277]/) e--
          r = substr(L, s, e - s + 1)
          if (s > 1) r = "..." r
          if (e < n) r = r "..."
        }
        sub(/^ +/, "", r); sub(/ +$/, "", r)
        return r
      }
      # "" não há declaração · "!" há, mas não é um caminho honrável · senão o candidato
      function cand_de(rest,   i, r2, j, c, n, w, k, t, u, g, cur, q) {
        KE = 0; cur = 1
        i = index(rest, "`")
        if (i > 0) {
          if (!gap_ok(substr(rest, 1, i - 1))) return ""
          r2 = substr(rest, i + 1); j = index(r2, "`")
          if (!j) return "!"
          c = substr(r2, 1, j - 1)
          if (c == "" || c !~ /^[A-Za-z0-9_.\/-]+$/) return "!"
          KE = i + j
          return c
        }
        n = split(rest, w, /[ \t]+/); g = ""
        for (k = 1; k <= n; k++) {
          t = w[k]; if (t == "") continue
          q = index(substr(rest, cur), t); cur += q - 1 + length(t)
          if (t ~ /^\[/) return gap_ok(g " ") ? "!" : ""
          u = t; gsub(/^\*+|[*.,;:]+$/, "", u)
          if (u ~ /^[A-Za-z0-9_.\/-]+$/ && (u ~ /\// || u ~ /\.md$/)) { KE = cur - 1; return gap_ok(g " ") ? u : "" }
          g = g " " t
        }
        return ""
      }
      { sub(/\r$/, ""); L = $0 }
      fence {
        q = L; sub(/^[ \t>]*/, "", q)
        if (substr(q, 1, 1) == fch && match(q, /^(`+|~+)/) && RLENGTH >= fl) { r = substr(q, RLENGTH + 1); if (r ~ /^[ \t]*$/) fence = 0 }
        next
      }
      {
        res = ""; rest = L
        while (1) {
          if (incom) { e = index(rest, "-->"); if (!e) { rest = ""; break }; rest = substr(rest, e + 3); incom = 0; continue }
          b = index(rest, "<!--"); if (!b) { res = res rest; break }
          res = res substr(rest, 1, b - 1); rest = substr(rest, b + 4); incom = 1
        }
        L = res; gsub(/[\001-\037\177]/, " ", L)
        if (L ~ /^[ \t]*$/) next
        q = L; sub(/^[ \t>]*/, "", q)
        if (q ~ /^(```|~~~)/) { fch = substr(q, 1, 1); match(q, /^(`+|~+)/); fl = RLENGTH; fence = 1; next }
      }
      {
        s = tolower(L); off = 0; nc = 0
        while (match(s, /registo de decis(ões|oes)|registo adr|backlog/)) {
          p = off + RSTART; len = RLENGTH
          pre = (p > 1) ? substr(L, p - 1, 1) : " "; pos2 = substr(L, p + len, 2)
          if (pre !~ /[A-Za-z0-9_.\/-]/ && pos2 !~ /^[A-Za-z0-9_\/-]/ && pos2 !~ /^\.[A-Za-z0-9]/ && crases(substr(L, 1, p - 1)) % 2 == 0) {
            c = cand_de(substr(L, p + len))
            if (c != "") { nc++; if (nc == 1) { A = p; B = p + len - 1 + KE; C = c; K = (tolower(substr(L, p, len)) == "backlog") ? "ficheiro" : "qualquer" } }
          }
          off = off + RSTART + RLENGTH - 1; s = substr(s, RSTART + RLENGTH)
        }
        if (!nc) next
        if (nc > 1) { K = "ambiguo"; C = "-" }
        print K "\t" C "\t" janela(L, A, B)
      }' "$ROOT/CLAUDE.md")"
    while IFS="$(printf '\t')" read -r kind cand linha; do
      [ -n "$kind" ] || continue
      [ "$kind" != ambiguo ] || parar "CLAUDE.md tem duas palavras-chave com caminho na mesma linha"
      case "$cand" in /*|~*) parar "CLAUDE.md nomeia um caminho absoluto";; esac
      case "$cand" in !|*[!A-Za-z0-9_./-]*) parar "CLAUDE.md nomeia um caminho que não se consegue honrar";; esac
      rel="${cand#./}"; rel="${rel%/}"
      case "/$rel/" in */../*) parar "CLAUDE.md nomeia um caminho com «..»";; esac
      case "/$rel/" in *//*|*/./*) parar "CLAUDE.md nomeia um caminho que não se consegue honrar";; esac
      [ -n "$rel" ] || parar "CLAUDE.md nomeia a raiz do projecto"
      f="$(aceitar "$rel" "$kind")"; rc=$?
      case "$rc" in
        0) ;;
        1) continue;;
        *) parar "CLAUDE.md nomeia um destino que não serve (fora do projecto, tipo errado, .git, .env ou CLAUDE.md)";;
      esac
      if [ -z "$UNICO" ]; then UNICO="$f"; LINHA_U="$linha"
      elif [ "$UNICO" != "$f" ]; then parar "CLAUDE.md declara dois destinos diferentes"
      fi
    done <<EOT
$LINHAS
EOT
    [ -z "$UNICO" ] || emitir declarado "$UNICO" "$LINHA_U"
  fi

  # 2. 3. 4. fontes por convenção
  f="$(aceitar BACKLOG.md ficheiro)"; rc=$?
  [ "$rc" = 2 ] && perigo_seguinte "BACKLOG.md sai do projecto"
  [ "$rc" = 0 ] && emitir backlog "$f"
  if [ -d "$ROOT/docs/decisions" ]; then
    f="$(aceitar docs/decisions qualquer)"; rc=$?
    [ "$rc" = 2 ] && perigo_seguinte "docs/decisions sai do projecto"
    [ "$rc" = 0 ] && [ -d "$f" ] && emitir decisoes "$f"
  fi
  f="$(aceitar design-review/00-registo.md ficheiro)"; rc=$?
  [ "$rc" = 2 ] && perigo_seguinte "design-review/00-registo.md sai do projecto"
  [ "$rc" = 0 ] && emitir design-review "$f"
  [ -n "$EMITIDOS" ] && { echo "$EMITIDOS"; exit 0; }
  exit 3
}

# Raiz = o --cwd; se este não tem destino, os subdirectórios com .git (directório) imediatamente abaixo.
out="$(descobrir "$CWDF")"; rc=$?
[ "$rc" = 0 ] && { echo "$out"; exit 0; }
[ "$rc" = 4 ] && nenhum
ACHADOS=""; N=0
while IFS= read -r g; do
  [ -n "$g" ] || continue
  d="$(dirname "$g")"; [ "$d" != "$CWDF" ] || continue
  out="$(descobrir "$d")"; rc=$?
  [ "$rc" = 4 ] && nenhum
  [ "$rc" = 0 ] || continue
  N=$((N+1)); ACHADOS="$out"
done <<EOT
$(find "$CWDF" -maxdepth 2 -name .git -type d 2>/dev/null | LC_ALL=C sort)
EOT
if [ "$N" = 1 ]; then echo "$ACHADOS"; exit 0; fi
[ "$N" -gt 1 ] && nenhum "há mais de um repositório abaixo do --cwd com destino"
nenhum
