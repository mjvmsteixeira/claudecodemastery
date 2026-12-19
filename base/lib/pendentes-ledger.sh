#!/usr/bin/env bash
# pendentes-ledger.sh — o ledger de pendentes de um projecto: caminho e escrita idempotente.
#
# Uso:  pendentes-ledger.sh path   --cwd <dir>
#       pendentes-ledger.sh append --cwd <dir>   (TSV de pendentes-scan.sh no stdin)
# Ledger: ~/.prumo/pendentes/<basename>-<sha12>.md, sha12 = 12 primeiros hex do sha256 do caminho
#   absoluto do projecto. Identidade é o caminho, nunca o nome da pasta. Fora de qualquer repo.
# append: anexa os blocos cujo id (p- + 6 primeiros caracteres de bloco_chave, a função do scan)
#   ainda não está no ledger, como itens `por-triar` (bloco inteiro neutralizado, em citação `> `); imprime o número de itens novos.
#   Linha recusada (base64 inválido, bloco vazio, colisão de id) é nomeada em stderr e o exit é 1.
#   A linha de metadados leva `papel` (user|assistant) e `chave` (16 hex de bloco_chave, para distinguir colisão de repetição).
#   Os itens novos são anexados por ordem de data (o ficheiro continua append-only).
#   Só cria e anexa: nunca apaga nem reescreve o que já lá está.
set -uo pipefail

. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/pendentes-scan.sh"

uso() { echo "uso: pendentes-ledger.sh {path|append} --cwd <dir>" >&2; exit 2; }
[ $# -ge 1 ] || uso
CMD="$1"; shift
CWD=""
while [ $# -gt 0 ]; do
  case "$1" in
    --cwd) [ $# -ge 2 ] || uso; CWD="$2"; shift 2 ;;
    *) uso ;;
  esac
done
case "$CMD" in path|append) ;; *) uso ;; esac
[ -n "$CWD" ] || uso
command -v python3 >/dev/null 2>&1 || { echo "pendentes-ledger: python3 não encontrado no PATH" >&2; exit 3; }

if [ -d "$CWD" ]; then CWD="$(cd "$CWD" && pwd -P)"; fi
CWD="${CWD%/}"
NOME="$(basename "${CWD:-/}" | sed 's/[^A-Za-z0-9._-]/-/g')"
[ -n "$NOME" ] && [ "$NOME" != "/" ] || NOME="raiz"
SHA12="$(printf '%s' "$CWD" | shasum -a 256 | cut -c1-12)"
LEDGER="$HOME/.prumo/pendentes/$NOME-$SHA12.md"

if [ "$CMD" = path ]; then printf '%s\n' "$LEDGER"; exit 0; fi

# Uma linha por segmento do bloco (separador " ⏎ "), sem Cc nem Cf (RLO, espaço de largura zero, ...) e com
# separadores tratados como espaço: o ledger é lido por pessoas.
IFS= read -r -d '' PY_LIMPA <<'PYEOF'
import sys, unicodedata
def limpa(t):
    t = "".join(" " if unicodedata.category(c) in ("Zl", "Zp") or c == "\t" else c
                for c in t if unicodedata.category(c) not in ("Cc", "Cf") or c == "\t")
    return " ".join(t.split())
t = sys.stdin.read().replace("\n", " ⏎ ")
sys.stdout.write("\n".join(limpa(x) for x in t.split(" ⏎ ")) + "\n")
PYEOF

mkdir -p "$(dirname "$LEDGER")"
if [ ! -e "$LEDGER" ]; then
  {
    printf '# Pendentes — %s\n\n' "$CWD"
    printf '> Mudar o campo `estado` à mão é respeitado (incluindo `descartado`, com a razão).\n'
    printf '> Apagar um bloco faz o item voltar na corrida seguinte, como novo: o ledger é a memória.\n\n'
  } > "$LEDGER"
fi
[ -z "$(tail -c1 "$LEDGER")" ] || printf '\n' >> "$LEDGER"

IFS= read -r -d '' PY_DECODE <<'PYEOF'
import sys, base64
sys.stdout.buffer.write(base64.b64decode(sys.stdin.read(), validate=True))
PYEOF

# Título: primeira linha, cortada às 80 letras numa fronteira de palavra, com reticências.
IFS= read -r -d '' PY_TITULO <<'PYEOF'
import sys
t = sys.stdin.read().split("\n", 1)[0]
if len(t) > 80:
    corte = t[:80]
    if t[80] != " " and " " in corte:
        corte = corte.rsplit(" ", 1)[0]
    t = corte.rstrip(" ,;:.-") + "…"
sys.stdout.write(t)
PYEOF

# id -> chave completa, lida da linha de metadados; itens antigos sem `chave:` ficam com chave vazia.
EXISTENTES="$(awk '/^### p-[0-9a-f]{6}/ { id=substr($2,1,8); if (id ~ /^p-[0-9a-f]{6}$/) { cur=id; print id " " } next }
  /^- estado:/ && cur != "" { if (match($0, /chave: [0-9a-f]+/)) print cur " " substr($0, RSTART+7, RLENGTH-7); cur="" }' "$LEDGER")"
N=0 RECUSADAS=0
TAB="$(printf '\t')"
ENTRADA="$(sort -s -t "$TAB" -k2,2)"
while IFS="$TAB" read -r sessao data papel b64; do
  [ -n "${sessao}${data}${papel}${b64}" ] || continue
  if [ -z "${b64:-}" ]; then
    echo "pendentes-ledger: linha recusada (sessão '$sessao'): sem bloco" >&2; RECUSADAS=$((RECUSADAS+1)); continue
  fi
  if ! bloco="$(printf '%s' "$b64" | python3 -I -c "$PY_DECODE" 2>/dev/null)" || [ -z "$bloco" ]; then
    echo "pendentes-ledger: linha recusada (sessão '$sessao'): base64 inválido ou bloco vazio" >&2; RECUSADAS=$((RECUSADAS+1)); continue
  fi
  chave="$(printf '%s' "$bloco" | bloco_chave)"
  id="p-${chave:0:6}"
  if grep -q "^$id " <<<"$EXISTENTES"; then
    antiga="$(grep "^$id ." <<<"$EXISTENTES" | head -1 | cut -d' ' -f2)"
    if [ -n "$antiga" ] && [ "$antiga" != "${chave:0:16}" ]; then
      echo "pendentes-ledger: colisão de id $id (sessão '$sessao'): outro bloco já usa este id; pendência NÃO registada" >&2
      RECUSADAS=$((RECUSADAS+1))
    fi
    continue
  fi
  limpo="$(printf '%s' "$bloco" | python3 -I -c "$PY_LIMPA")"
  titulo="$(printf '%s\n' "$limpo" | python3 -I -c "$PY_TITULO")"
  sessao_l="$(printf '%s' "$sessao" | tr -cd 'A-Za-z0-9._-')"
  data_l="$(printf '%s' "$data" | tr -cd '0-9-')"
  papel_l="$(printf '%s' "$papel" | tr -cd '[:lower:]')"
  {
    printf '### %s · %s\n' "$id" "$titulo"
    printf -- '- estado: por-triar · classe: — · confiança: — · papel: %s · chave: %s\n' "${papel_l:-—}" "${chave:0:16}"
    printf -- '- origem: %s (%s) — 1 menção\n' "$sessao_l" "$data_l"
    printf -- '- bloco:\n'
    printf '%s\n' "$limpo" | sed 's/^/> /'
    printf '\n'
  } >> "$LEDGER"
  EXISTENTES="$EXISTENTES
$id ${chave:0:16}"
  N=$((N+1))
done <<LINHAS
$ENTRADA
LINHAS
printf '%s\n' "$N"
if [ "$RECUSADAS" != 0 ]; then
  echo "pendentes-ledger: $RECUSADAS linha(s) recusada(s); ver acima" >&2
  exit 1
fi
