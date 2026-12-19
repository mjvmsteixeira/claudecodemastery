#!/usr/bin/env bash
# pendentes-scan.sh — resolve as pastas de transcrições de um projecto e extrai o texto das sessões.
#
# Uso:  pendentes-scan.sh --cwd <dir> [--exclude-session <id>] [--incluir-sessao-viva] [--projects-root <dir>] [--list-folders]
# Pastas: o cwd e cada directório com .git abaixo dele (nunca os ancestrais), mais `archived/`.
#   Nome da pasta de transcrições = caminho absoluto com cada carácter fora de [A-Za-z0-9] -> '-'.
# Saída: TSV de 4 colunas, um bloco de pendência por linha: sessao, data_iso (AAAA-MM-DD), papel,
#   bloco_base64. Padrões e ruído de harness vêm de skills/prumo-pendentes/references/deteccao.md.
#   Sessões com menos de 2 mensagens com texto são descartadas. Sessão = basename sem .jsonl.
#   Dedupe por bloco_chave (sha256 dos 200 primeiros alfanuméricos): fica o primeiro.
#   Sessão viva: por defeito, qualquer transcrição modificada nos últimos 120 s é excluída (a sessão que
#   está a escrever o ledger não pode alimentá-lo: o ledger é append-only e a contaminação seria permanente).
#   --incluir-sessao-viva desliga esta exclusão. --exclude-session <id> é o complemento exacto para quando o
#   id é conhecido (fase 5, payload do hook). LIMITAÇÃO: é uma heurística de mtime; uma sessão parada há mais
#   de dois minutos já não é apanhada por ela e só --exclude-session a exclui.
#   --mensagens: depuração, uma linha por mensagem (sessão, tipo, timestamp, texto com " ⏎ "), sem detecção.
#   --list-folders imprime só as pastas resolvidas. Sem pastas: stdout vazio, nota em stderr, exit 0.
# `source` deste ficheiro só define funções (bloco_chave); o id do ledger usa a mesma.
# --projects-root existe só para os testes (default ~/.claude/projects).
set -uo pipefail

PADROES_MD="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../skills/prumo-pendentes/references/deteccao.md"

IFS= read -r -d '' PY_CHAVE <<'PYEOF'
import hashlib
def chave(bloco):
    alnum = "".join(c for c in bloco if c.isalnum())
    return hashlib.sha256(alnum[:200].encode("utf-8")).hexdigest()
PYEOF

IFS= read -r -d '' PY_MAIN <<'PYEOF'
import sys, re, base64, unicodedata
modo, md = sys.argv[1], sys.argv[2]

def fence(nome):
    dentro, out = False, []
    for l in open(md, encoding="utf-8").read().split("\n"):
        if l.startswith("```"):
            dentro = (l[3:].strip() == nome) and not dentro
            continue
        if dentro and l.strip() and not l.lstrip().startswith("#"):
            out.append(l.rstrip())
    return out

QUEBRAS = {"\r\n": "\n", "\r": "\n", "\u2028": "\n", "\u2029": "\n", "\u0085": "\n"}
def neutraliza(t):
    for k, v in QUEBRAS.items():
        t = t.replace(k, v)
    t = t.replace("\t", " ")
    return "".join(c for c in t if c == "\n" or unicodedata.category(c) != "Cc")

def mensagens():
    for l in sys.stdin.read().split("\n"):
        if not l:
            continue
        sid, tipo, ts, b = l.split("\t", 3)
        yield sid, tipo, ts, base64.b64decode(b).decode("utf-8", "replace")

if modo == "msgs":
    for sid, tipo, ts, t in mensagens():
        sys.stdout.write("%s\t%s\t%s\t%s\n" % (sid, tipo, ts, t.replace("\n", " ⏎ ").replace("\t", " ⏎ ")))
    sys.exit(0)

padroes = [re.compile(p, re.I) for p in fence("padroes")]
tags, inicios = [], []
for l in fence("ruido"):
    k, _, v = l.partition(":")
    (tags if k == "tag" else inicios).append(v.strip())
tag_res = [re.compile(r"<%s\b[^>]*>.*?</%s>" % (re.escape(t), re.escape(t)), re.S) for t in tags]

vistos = set()
for sid, tipo, ts, t in mensagens():
    for r in tag_res:
        t = r.sub("", t)
    if any(t.lstrip().startswith(i) for i in inicios):
        continue
    linhas = [x.strip() for x in neutraliza(t).split("\n")]
    linhas = [x for x in linhas if x]
    for i, x in enumerate(linhas):
        if any(p.search(x) for p in padroes):
            bloco = " ⏎ ".join(linhas[i:i + 12])
            k = chave(bloco)
            if k not in vistos:
                vistos.add(k)
                data = ts[:10] if re.match(r"\d{4}-\d{2}-\d{2}", ts) else "0000-00-00"
                sys.stdout.write("%s\t%s\t%s\t%s\n" % (sid, data, tipo, base64.b64encode(bloco.encode("utf-8")).decode("ascii")))
            break
PYEOF

bloco_chave() { python3 -I -c "$PY_CHAVE
import sys
sys.stdout.write(chave(sys.stdin.read()) + '\\n')"; }

[ "${BASH_SOURCE[0]}" != "$0" ] && return 0


CWD="" EXCLUDE="" VIVA=0 ROOT="$HOME/.claude/projects" LIST=0 MODO=blocos
while [ $# -gt 0 ]; do
  case "$1" in
    --cwd|--exclude-session|--projects-root)
      [ $# -ge 2 ] || { echo "pendentes-scan: $1 requer um valor" >&2; exit 2; }
      case "$1" in
        --cwd) CWD="$2" ;;
        --exclude-session) EXCLUDE="$2" ;;
        --projects-root) ROOT="$2" ;;
      esac
      shift 2 ;;
    --list-folders) LIST=1; shift ;;
    --incluir-sessao-viva) VIVA=1; shift ;;
    --mensagens) MODO=msgs; shift ;;
    *) echo "pendentes-scan: argumento desconhecido: $1" >&2; exit 2 ;;
  esac
done
command -v python3 >/dev/null 2>&1 || { echo "pendentes-scan: python3 não encontrado no PATH" >&2; exit 3; }
[ -f "$PADROES_MD" ] || { echo "pendentes-scan: padrões em falta: $PADROES_MD" >&2; exit 3; }
command -v jq >/dev/null 2>&1 || { echo "pendentes-scan: jq não encontrado no PATH" >&2; exit 3; }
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

JQ='select(type=="object" and (.type=="user" or .type=="assistant"))
  | {t: .type, ts: ((.timestamp | strings) // ""),
     txt: ((.message | if type=="object" then .content else null end)
           | if type=="string" then .
             elif type=="array" then (map(select(type=="object" and .type=="text" and (.text|type)=="string") | .text) | join("\n"))
             else "" end)}
  | select((.txt|length) > 0)
  | "\(.t)\t\(.ts)\t\(.txt | @base64)"'

{ printf '%s' "$FOLDERS" | while IFS= read -r f; do
  for file in "$f"/*.jsonl "$f"/archived/*.jsonl; do
    [ -f "$file" ] || continue
    sid="$(basename "$file" .jsonl)"
    [ -n "$EXCLUDE" ] && [ "$sid" = "$EXCLUDE" ] && continue
    if [ "$VIVA" = 0 ] && [ -n "$(find "$file" -mmin -2 2>/dev/null)" ]; then
      echo "pendentes-scan: sessão viva ignorada (modificada há menos de 120 s): $sid" >&2
      continue
    fi
    lines="$(jq -R -r "fromjson? | $JQ" "$file" 2>"${TMPDIR:-/tmp}/pendentes-jq.$$")"; rc=$?
    if [ "$rc" != 0 ]; then
      echo "pendentes-scan: jq falhou em $file (exit $rc): $(head -c 200 "${TMPDIR:-/tmp}/pendentes-jq.$$" | tr '\n' ' ')" >&2
    fi
    rm -f "${TMPDIR:-/tmp}/pendentes-jq.$$"
    [ -n "$lines" ] || continue
    [ "$(printf '%s\n' "$lines" | wc -l | tr -d ' ')" -ge 2 ] || continue
    printf '%s\n' "$lines" | sed "s/^/$sid	/"
  done
done; } | python3 -I -c "$PY_CHAVE
$PY_MAIN" "$MODO" "$PADROES_MD"
exit 0
