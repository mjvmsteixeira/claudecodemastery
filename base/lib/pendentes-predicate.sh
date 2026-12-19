#!/usr/bin/env bash
# pendentes-predicate.sh — corre um predicado read-only e diz se o pendente ainda está aberto.
#
# Uso:  pendentes-predicate.sh --meaning open-on-success|open-on-failure [--timeout N] [--project-root <dir>] -- <comando> [args…]
# stdout: uma palavra — aberto | fechado | indeterminado. Exit 0 quando correu; exit 2 quando o comando foi
#   recusado (a razão vai para stderr); 3 se faltar timeout e perl.
# O comando chega como argv já separado e executa-se sem shell. Só 0 e 1 são respostas do comando
#   (open-on-success: 0=aberto 1=fechado; open-on-failure: 1=aberto 0=fechado). Qualquer outro código
#   (2+, 124 timeout, 126/127 não executável ou em falta, sinais) é `indeterminado`, nunca `fechado`.
# Allowlist de verbos: test [ ls stat cat head tail wc grep rg find jq git curl true false, e caminhos *.sh
#   dentro de --project-root (sem --project-root nenhum .sh é aceite; sem `..`, sem symlink, regular e executável).
#   git: log show tag status diff ls-files rev-parse grep branch remote (tag/branch só em listagem; grep sem -O/--open-files-in-pager).
#     log/show/diff levam --no-ext-diff --no-textconv forçados (diff.external e textconv executam programas do .git/config).
#   curl: sem -o -O -T -d --data* -F --json -K, -X só GET/HEAD; força -s -m <timeout>.
#   Recusados em todos os elementos: ; & | > < ` $( ${ newline, e argv com mais de 12 elementos.
# --timeout: segundos, default 10. Usa timeout/gtimeout; sem eles, perl -e alarm.
#   PENDENTES_PREDICATE_TIMEOUT_IMPL=perl força o fallback perl (existe só para os testes exercitarem os dois caminhos).
set -uo pipefail

uso() { echo "uso: pendentes-predicate.sh --meaning open-on-success|open-on-failure [--timeout N] [--project-root <dir>] -- <comando> [args…]" >&2; exit 2; }
recusa() { echo "pendentes-predicate: recusado: $1" >&2; exit 2; }

MEANING=""; TMO=10; ROOT=""
while [ $# -gt 0 ]; do
  case "$1" in
    --meaning) [ $# -ge 2 ] || uso; MEANING="$2"; shift 2 ;;
    --timeout) [ $# -ge 2 ] || uso; TMO="$2"; shift 2 ;;
    --project-root) [ $# -ge 2 ] || uso; ROOT="$2"; shift 2 ;;
    --) shift; break ;;
    *) uso ;;
  esac
done
case "$MEANING" in open-on-success|open-on-failure) ;; *) uso ;; esac
case "$TMO" in ''|*[!0-9]*) uso ;; esac
[ "$TMO" -ge 1 ] || uso
[ $# -ge 1 ] || uso
[ $# -le 12 ] || recusa "argv com $# elementos (máximo 12)"

NL=$'\n'; CR=$'\r'
for a in "$@"; do
  case "$a" in
    *';'*|*'&'*|*'|'*|*'>'*|*'<'*|*'`'*|*'$('*|*'${'*|*"$NL"*|*"$CR"*)
      recusa "metacarácter de shell no argumento '$a'" ;;
  esac
done

VERBO="$1"; shift
ARGS=("$@")
CMD=()

case "$VERBO" in
  test|'['|ls|stat|cat|head|tail|wc|grep|true|false) CMD=("$VERBO" ${ARGS[@]+"${ARGS[@]}"}) ;;
  rg)
    for a in ${ARGS[@]+"${ARGS[@]}"}; do
      case "$a" in --pre|--pre=*|--hostname-bin|--hostname-bin=*) recusa "rg: opção $a executa programas" ;; esac
    done
    CMD=(rg ${ARGS[@]+"${ARGS[@]}"}) ;;
  jq) CMD=(jq ${ARGS[@]+"${ARGS[@]}"}) ;;
  find)
    for a in ${ARGS[@]+"${ARGS[@]}"}; do
      case "$a" in -exec|-execdir|-ok|-okdir|-delete|-fprint|-fprint0|-fprintf|-fls) recusa "find: $a não é read-only" ;; esac
    done
    CMD=(find ${ARGS[@]+"${ARGS[@]}"}) ;;
  git)
    SUB="${ARGS[0]:-}"
    case "$SUB" in
      log|show|status|diff|ls-files|rev-parse|grep) ;;
      tag|branch|remote) ;;
      *) recusa "git: subcomando '$SUB' (verbo git recusado)" ;;
    esac
    LISTA=0; POSICIONAL=0; i=0
    for a in "${ARGS[@]}"; do
      i=$((i+1)); [ "$i" = 1 ] && continue
      case "$a" in
        --output|--output=*) recusa "git: $a escreve ficheiros" ;;
        --ext-diff|--textconv) recusa "git: $a executa programas do .git/config" ;;
        --list|-l|--contains|--contains=*|--no-contains|--points-at|--points-at=*|--merged|--merged=*|--no-merged|--no-merged=*|--show-current|--sort=*|--format=*) LISTA=1 ;;
      esac
      case "$SUB:$a" in
        grep:-O*|grep:--open-files-in-pager*|grep:-[!-]*O*) recusa "git grep: $a executa um pager arbitrário" ;;
        branch:-d|branch:-D|branch:--delete|branch:-m|branch:-M|branch:--move|branch:-c|branch:-C|branch:--copy|branch:-f|branch:--force|branch:-u|branch:--set-upstream-to*|branch:--unset-upstream|branch:--edit-description|branch:-t|branch:--track*|branch:--create-reflog) recusa "git branch $a altera refs" ;;
        tag:-d|tag:--delete|tag:-a|tag:-s|tag:-u|tag:-f|tag:--force|tag:-m|tag:-F|tag:-e|tag:--annotate|tag:--sign) recusa "git tag $a altera refs" ;;
      esac
      case "$a" in -*) ;; *) POSICIONAL=1 ;; esac
    done
    case "$SUB" in
      branch|tag) [ "$POSICIONAL" = 0 ] || [ "$LISTA" = 1 ] || recusa "git $SUB com argumento posicional cria ref (usar --list)" ;;
      remote)
        case "${ARGS[1]:-}" in ''|-v|--verbose|get-url|show) ;; *) recusa "git remote ${ARGS[1]:-} altera configuração" ;; esac ;;
    esac
    case "$SUB" in
      log|show|diff) CMD=(git "$SUB" --no-ext-diff --no-textconv "${ARGS[@]:1}") ;;
      *) CMD=(git "${ARGS[@]}") ;;
    esac ;;
  curl)
    i=0; N=${#ARGS[@]}
    while [ "$i" -lt "$N" ]; do
      a="${ARGS[$i]}"; i=$((i+1))
      case "$a" in
        --output|--output=*|--remote-name*|--upload-file*|--data*|--form*|--json*|--config*|--create-dirs|--dump-header*|--trace*|--cookie-jar*) recusa "curl: $a recusado" ;;
        -X|--request)
          v="${ARGS[$i]:-}"; i=$((i+1))
          case "$v" in GET|HEAD) ;; *) recusa "curl: -X $v (só GET ou HEAD)" ;; esac ;;
        --request=*)
          case "${a#--request=}" in GET|HEAD) ;; *) recusa "curl: $a (só GET ou HEAD)" ;; esac ;;
        -X?*)
          case "${a#-X}" in GET|HEAD) ;; *) recusa "curl: $a (só GET ou HEAD)" ;; esac ;;
        --*) ;;
        -?*)
          case "$a" in
            *[oOTdFK]*) recusa "curl: $a contém opção de escrita/envio" ;;
          esac ;;
      esac
    done
    CMD=(curl -s -m "$TMO" "${ARGS[@]}") ;;
  *.sh)
    [ -n "$ROOT" ] || recusa "$VERBO: .sh sem --project-root"
    case "$VERBO" in */*) ;; *) recusa "$VERBO: .sh sem caminho" ;; esac
    case "/$VERBO/" in */../*) recusa "$VERBO: caminho com '..'" ;; esac
    [ -d "$ROOT" ] || recusa "--project-root '$ROOT' não é directório"
    [ -L "$VERBO" ] && recusa "$VERBO: symlink"
    [ -f "$VERBO" ] || recusa "$VERBO: não é ficheiro regular"
    [ -x "$VERBO" ] || recusa "$VERBO: não é executável"
    RAIZ="$(cd "$ROOT" && pwd -P)"
    DIR="$(cd "$(dirname "$VERBO")" 2>/dev/null && pwd -P)" || recusa "$VERBO: directório ilegível"
    RESOLVIDO="$DIR/$(basename "$VERBO")"
    case "$RESOLVIDO" in "$RAIZ"/*) ;; *) recusa "$VERBO: fora do projecto $RAIZ" ;; esac
    CMD=("$RESOLVIDO" ${ARGS[@]+"${ARGS[@]}"}) ;;
  *) recusa "verbo '$VERBO' fora da allowlist" ;;
esac

TO=""
[ "${PENDENTES_PREDICATE_TIMEOUT_IMPL:-}" = perl ] || TO="$(command -v timeout || command -v gtimeout || true)"
if [ -n "$TO" ]; then
  "$TO" -k 1 "$TMO" "${CMD[@]}" >/dev/null 2>&1 </dev/null; rc=$?
elif command -v perl >/dev/null 2>&1; then
  perl -e 'alarm shift; exec {$ARGV[0]} @ARGV; exit($!{ENOENT} ? 127 : 126)' "$TMO" "${CMD[@]}" >/dev/null 2>&1 </dev/null; rc=$?
else
  echo "pendentes-predicate: nem timeout nem perl no PATH" >&2; exit 3
fi

case "$rc" in
  0) [ "$MEANING" = open-on-success ] && echo aberto || echo fechado ;;
  1) [ "$MEANING" = open-on-success ] && echo fechado || echo aberto ;;
  *) echo indeterminado ;;
esac
exit 0
