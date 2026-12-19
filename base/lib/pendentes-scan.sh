#!/usr/bin/env bash
# pendentes-scan.sh — resolve as pastas de transcrições de um projecto e extrai o texto das sessões.
#
# Uso:  pendentes-scan.sh --cwd <dir> [--exclude-session <id>] [--incluir-sessao-viva] [--projects-root <dir>] [--list-folders]
#                    [--state <ficheiro>] [--state-out <ficheiro>]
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
#   Exit 3: jq/python3/deteccao.md em falta, ou a extracção Python rebentou a meio (a varredura não aconteceu).
#   --list-folders imprime só as pastas resolvidas. Sem pastas: stdout vazio, nota em stderr, exit 0.
# Incremental: --state <ficheiro> é o TSV de `pendentes-ledger.sh state` (sessao · n · bytes · sha256 do prefixo · filtro);
#   --state-out <ficheiro> recebe as linhas novas das sessões processadas (o ledger funde-as com `state --write`,
#   só depois de o `append` ter corrido bem). Uma sessão só é saltada ou lida a partir do byte guardado se TODAS estas
#   condições valerem: há entrada, a impressão do filtro (jq + extracção + deteccao.md) é a de hoje, o ficheiro não
#   encolheu e o sha256 dos primeiros `bytes` é o guardado (as transcrições são append-only; isto é o que o prova).
#   Qualquer falha reprocessa a sessão inteira: falha fechada. Sem --state, sem entrada ou com o ficheiro ilegível:
#   «nunca varri», tudo é processado. Nunca se regista (nem se salta depois) uma sessão ignorada por viva ou excluída,
#   com menos de 2 mensagens, com erro do jq, ou cujo id aparece em dois ficheiros na mesma corrida.
#   O prefixo registado acaba sempre num \n: uma última linha ainda sem \n é emitida mas não contada.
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


CWD="" EXCLUDE="" VIVA=0 ROOT="$HOME/.claude/projects" LIST=0 MODO=blocos STATE_IN="" STATE_OUT=""
while [ $# -gt 0 ]; do
  case "$1" in
    --cwd|--exclude-session|--projects-root|--state|--state-out)
      [ $# -ge 2 ] || { echo "pendentes-scan: $1 requer um valor" >&2; exit 2; }
      case "$1" in
        --cwd) CWD="$2" ;;
        --exclude-session) EXCLUDE="$2" ;;
        --projects-root) ROOT="$2" ;;
        --state) STATE_IN="$2" ;;
        --state-out) STATE_OUT="$2" ;;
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
[ -z "$STATE_OUT" ] || : > "$STATE_OUT" || { echo "pendentes-scan: --state-out não é escrevível" >&2; exit 2; }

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

FILTRO="$( { printf 'estado-v1'; printf '%s' "$JQ"; printf '%s' "$PY_MAIN"; cat "$PADROES_MD"; } | shasum -a 256 | cut -c1-16)"
STATE_DATA=""
if [ -n "$STATE_IN" ]; then
  if [ -r "$STATE_IN" ]; then STATE_DATA="$(cat "$STATE_IN")"
  else echo "pendentes-scan: --state ilegível ($STATE_IN): varredura completa" >&2; fi
fi

TMPW="$(mktemp -d "${TMPDIR:-/tmp}/pendentes-scan.XXXXXX")" || { echo "pendentes-scan: sem directório temporário" >&2; exit 3; }
trap 'rm -rf "$TMPW"' EXIT
ROWS="$TMPW/rows"; SNAP="$TMPW/snap"; : > "$ROWS"

FILES=""
while IFS= read -r f; do
  [ -n "$f" ] || continue
  for file in "$f"/*.jsonl "$f"/archived/*.jsonl; do
    [ -f "$file" ] && FILES="$FILES$file
"
  done
done <<FOLDERS_EOF
$FOLDERS
FOLDERS_EOF
DUPS="$(printf '%s' "$FILES" | while IFS= read -r x; do [ -n "$x" ] && basename "$x" .jsonl; done | sort | uniq -d)"

hash_de() { shasum -a 256 | cut -c1-64; }
# runjq: stdin -> $lines, $rc
runjq() { lines="$(jq -R -r "fromjson? | $JQ" 2>"$TMPW/jq.err")"; rc=$?
  if [ "$rc" != 0 ]; then echo "pendentes-scan: jq falhou em $1 (exit $rc): $(head -c 200 "$TMPW/jq.err" | tr '\n' ' ')" >&2; fi; }
nlin() { if [ -n "$1" ]; then printf '%s\n' "$1" | wc -l | tr -d ' '; else echo 0; fi; }

{ printf '%s' "$FILES" | while IFS= read -r file; do
    [ -n "$file" ] || continue
    sid="$(basename "$file" .jsonl)"
    [ -n "$EXCLUDE" ] && [ "$sid" = "$EXCLUDE" ] && continue
    if [ "$VIVA" = 0 ] && [ -n "$(find "$file" -mmin -2 2>/dev/null)" ]; then
      echo "pendentes-scan: sessão viva ignorada (modificada há menos de 120 s): $sid" >&2
      continue
    fi
    dup=0; grep -qxF -- "$sid" <<<"$DUPS" && dup=1
    sz="$(wc -c < "$file" | tr -d ' ')"
    start=0 n_old=0
    if [ "$dup" = 0 ] && [ -n "$STATE_DATA" ]; then
      prev="$(printf '%s\n' "$STATE_DATA" | awk -F'\t' -v s="$sid" '$1==s {c++; r=$0} END {if (c==1) print r}')"
      if [ -n "$prev" ]; then
        IFS="	" read -r _ n0 b0 h0 f0 <<PREV_EOF
$prev
PREV_EOF
        case "$n0" in ''|*[!0-9]*) n0="" ;; esac
        case "$b0" in ''|*[!0-9]*) n0="" ;; esac
        if [ -n "$n0" ] && [ "$f0" = "$FILTRO" ] && [ "$b0" -gt 0 ] && [ "$b0" -le "$sz" ] \
           && [ "$(head -c "$b0" "$file" | hash_de)" = "$h0" ]; then
          [ "$b0" = "$sz" ] && continue
          start="$b0" n_old="$n0"
        fi
      fi
    fi
    head -c "$sz" "$file" > "$SNAP"
    L="$sz"
    if [ "$sz" -gt 0 ] && [ "$(tail -c1 "$SNAP" | od -An -tx1 | tr -d ' \n')" != 0a ]; then
      L=$((sz - $(tail -n1 "$SNAP" | wc -c | tr -d ' ')))
    fi
    runjq "$file" < <(head -c "$L" "$SNAP" | tail -c +$((start+1))); novas="$lines"; rc1=$rc
    if [ "$L" -lt "$sz" ]; then runjq "$file" < <(tail -c +$((L+1)) "$SNAP"); parcial="$lines"; rc2=$rc
    else parcial=""; rc2=0; fi
    n_new="$(nlin "$novas")"; n_par="$(nlin "$parcial")"
    [ $((n_old + n_new + n_par)) -ge 2 ] || continue
    all="$novas"
    if [ -n "$parcial" ]; then if [ -n "$all" ]; then all="$all
$parcial"; else all="$parcial"; fi; fi
    [ -n "$all" ] || continue
    printf '%s\n' "$all" | sed "s/^/$sid	/"
    if [ "$dup" = 0 ] && [ "$rc1" = 0 ] && [ "$rc2" = 0 ] && [ "$L" -gt 0 ] && [ $((n_old + n_new)) -ge 2 ]; then
      printf '%s\t%s\t%s\t%s\t%s\n' "$sid" "$((n_old + n_new))" "$L" "$(head -c "$L" "$SNAP" | hash_de)" "$FILTRO" >> "$ROWS"
    fi
  done; } | python3 -I -c "$PY_CHAVE
$PY_MAIN" "$MODO" "$PADROES_MD"
PRC=("${PIPESTATUS[@]}")
if [ -n "$STATE_OUT" ]; then
  if [ "${PRC[1]}" = 0 ]; then cat "$ROWS" > "$STATE_OUT"
  fi
fi
if [ "${PRC[1]}" != 0 ]; then
  echo "pendentes-scan: a extracção falhou (exit ${PRC[1]}): a varredura não aconteceu, estado não actualizado" >&2
  exit 3
fi
exit 0
