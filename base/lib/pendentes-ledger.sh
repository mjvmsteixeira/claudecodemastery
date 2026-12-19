#!/usr/bin/env bash
# pendentes-ledger.sh — o ledger de pendentes de um projecto: caminho e escrita idempotente.
#
# Uso:  pendentes-ledger.sh path   --cwd <dir>
#       pendentes-ledger.sh append --cwd <dir>   (TSV de pendentes-scan.sh no stdin)
# Ledger: ~/.prumo/pendentes/<basename>-<sha12>.md, sha12 = 12 primeiros hex do sha256 do caminho
#   absoluto do projecto. Identidade é o caminho, nunca o nome da pasta. Fora de qualquer repo.
# append: anexa os blocos cujo id (p- + 6 primeiros caracteres de bloco_chave, a função do scan)
#   ainda não está no ledger, como itens `por-triar` (bloco inteiro neutralizado, em citação `> `); imprime o número de itens novos.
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

EXISTENTES="$(grep -o '^### p-[0-9a-f]\{6\}' "$LEDGER" | sed 's/^### //')"
N=0
while IFS="$(printf '\t')" read -r sessao data papel b64; do
  [ -n "${b64:-}" ] || continue
  bloco="$(printf '%s' "$b64" | base64 -d 2>/dev/null)" || continue
  [ -n "$bloco" ] || continue
  chave="$(printf '%s' "$bloco" | bloco_chave)"
  id="p-${chave:0:6}"
  case "
$EXISTENTES
" in *"
$id
"*) continue ;; esac
  limpo="$(printf '%s' "$bloco" | python3 -I -c "$PY_LIMPA")"
  titulo="$(printf '%s\n' "$limpo" | sed -n '1p')"
  titulo="${titulo:0:80}"
  sessao_l="$(printf '%s' "$sessao" | tr -cd 'A-Za-z0-9._-')"
  data_l="$(printf '%s' "$data" | tr -cd '0-9-')"
  {
    printf '### %s · %s\n' "$id" "$titulo"
    printf -- '- estado: por-triar · classe: — · confiança: —\n'
    printf -- '- origem: %s (%s) — 1 menção\n' "$sessao_l" "$data_l"
    printf -- '- bloco:\n'
    printf '%s\n' "$limpo" | sed 's/^/> /'
    printf '\n'
  } >> "$LEDGER"
  EXISTENTES="$EXISTENTES
$id"
  N=$((N+1))
done
printf '%s\n' "$N"
