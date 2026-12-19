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
#   git: log show status diff ls-files rev-parse grep branch tag remote; flags por allowlist exacta de cada subcomando (o git aceita
#     prefixos únicos, uma denylist não fecha a classe). Sem curingas que levem texto a um motor de expansão: --format=*
#     e --pretty=* não existem (o stdout é descartado, formatar nunca muda o veredicto). Neutraliza com -c: core.fsmonitor=,
#     diff.external=, log.showSignature=false, e cada filter.<nome>.clean|smudge|process que o config do repositório definir
#     (descobertos com git config, não enumerados); log/show/diff levam --no-ext-diff --no-textconv. diff.ignoreSubmodules=all
#     (status/diff não entram nos submódulos; custo: alterações dentro de um submódulo não contam para o veredicto). tag/branch só em listagem; remote só sem args, -v ou get-url.
#   curl: allowlist -s -f -I -L (também em cluster, se todas as letras forem destas) -m N --connect-timeout N e longas
#     equivalentes; resto recusado; -q primeiro; força -s -m <timeout> no fim.
#   Recusados em todos os elementos: ; & | > < ` $( ${ newline, e argv com mais de 12 elementos.
# --timeout: segundos, default 10. Usa timeout/gtimeout; sem eles, perl -e alarm.
#   PENDENTES_PREDICATE_TIMEOUT_IMPL=perl força o fallback perl (existe só para os testes exercitarem os dois caminhos).
set -uo pipefail

uso() { echo "uso: pendentes-predicate.sh --meaning open-on-success|open-on-failure [--timeout N] [--project-root <dir>] -- <comando> [args…]" >&2; exit 2; }
recusa() { echo "pendentes-predicate: recusado: $1" >&2; exit 2; }

# Flags permitidas por subcomando git, por igualdade exacta: o parse-options do git aceita prefixos únicos
# (--open-f=...), por isso uma lista de recusas não fecha a classe. Número em -N e --max-count=N validado.
git_flag_ok() {
  local v
  case "$1:$2" in
    log:--max-count=*) v="${2#--max-count=}"; case "$v" in ''|*[!0-9]*) return 1 ;; esac; return 0 ;;
    log:-[0-9]*|log:-n[0-9]*) v="${2#-}"; v="${v#n}"; case "$v" in ''|*[!0-9]*) return 1 ;; esac; return 0 ;;
    rev-parse:--short=*) v="${2#--short=}"; case "$v" in ''|*[!0-9]*) return 1 ;; esac; return 0 ;;
    grep:-q|grep:-i|grep:-n|grep:-l|grep:-c|grep:-w|grep:-F|grep:-E|grep:-v|grep:-e) return 0 ;;
    grep:--quiet|grep:--ignore-case|grep:--line-number|grep:--files-with-matches|grep:--count|grep:--word-regexp|grep:--fixed-strings|grep:--extended-regexp|grep:--invert-match) return 0 ;;
    log:--oneline|log:--no-merges|log:--all|log:-p|log:--stat|log:--numstat|log:--name-only|log:--name-status|log:-z|log:-n|log:--max-count|log:--no-ext-diff|log:--no-textconv) return 0 ;;
    log:--grep=*|log:--author=*|log:--since=*|log:--until=*|log:--grep|log:--author|log:--since|log:--until) return 0 ;;
    show:--oneline|show:-s|show:-p|show:--stat|show:--numstat|show:--name-only|show:--name-status|show:-z|show:--no-ext-diff|show:--no-textconv) return 0 ;;
    diff:-p|diff:--stat|diff:--numstat|diff:--name-only|diff:--name-status|diff:--quiet|diff:--exit-code|diff:--cached|diff:-z|diff:--no-ext-diff|diff:--no-textconv) return 0 ;;
    status:--porcelain|status:--porcelain=v1|status:--porcelain=v2|status:-s|status:--short|status:-b|status:--branch|status:-z) return 0 ;;
    ls-files:--error-unmatch|ls-files:--cached|ls-files:--others|ls-files:--exclude-standard|ls-files:--modified|ls-files:--deleted|ls-files:-z) return 0 ;;
    rev-parse:--verify|rev-parse:-q|rev-parse:--quiet|rev-parse:--abbrev-ref|rev-parse:--short|rev-parse:--is-inside-work-tree|rev-parse:--show-toplevel|rev-parse:--git-dir) return 0 ;;
    branch:--list|branch:-l|branch:-a|branch:-r|branch:--all|branch:--remotes|branch:--show-current|branch:-v|branch:-vv|branch:--verbose) return 0 ;;
    branch:--contains|branch:--contains=*|branch:--merged|branch:--merged=*|branch:--no-merged|branch:--no-merged=*|branch:--points-at|branch:--points-at=*) return 0 ;;
    tag:--list|tag:-l|tag:--contains|tag:--contains=*|tag:--merged|tag:--merged=*|tag:--no-merged|tag:--no-merged=*|tag:--points-at|tag:--points-at=*) return 0 ;;
    remote:-v|remote:--verbose) return 0 ;;
  esac
  return 1
}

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
      log|show|status|diff|ls-files|rev-parse|grep|branch|tag|remote) ;;
      *) recusa "git: subcomando '$SUB' (verbo git recusado)" ;;
    esac
    REST=(); LISTA=0; POSICIONAL=0; PRIMEIRO=""; FIM=0; ESPERA=0; i=0
    for a in "${ARGS[@]}"; do
      i=$((i+1)); [ "$i" = 1 ] && continue
      if [ "$ESPERA" = 2 ]; then
        case "$a" in ''|*[!0-9]*) recusa "git $SUB: valor '$a' não numérico" ;; esac
        ESPERA=0; REST+=("$a"); continue
      fi
      if [ "$ESPERA" = 1 ]; then ESPERA=0; REST+=("$a"); continue; fi
      if [ "$FIM" = 1 ]; then POSICIONAL=1; REST+=("$a"); continue; fi
      case "$a" in
        --) FIM=1 ;;
        -*)
          git_flag_ok "$SUB" "$a" || recusa "git $SUB: opção '$a' fora da allowlist"
          case "$SUB:$a" in
            grep:-e|log:--grep|log:--author|log:--since|log:--until) ESPERA=1 ;;
            log:-n|log:--max-count) ESPERA=2 ;;
          esac
          case "$SUB:$a" in
            branch:--list|branch:-l|branch:--show-current|branch:--contains*|branch:--merged*|branch:--no-merged*|branch:--points-at*) LISTA=1 ;;
            tag:--list|tag:-l|tag:--contains*|tag:--merged*|tag:--no-merged*|tag:--points-at*) LISTA=1 ;;
          esac ;;
        *) POSICIONAL=1; [ -n "$PRIMEIRO" ] || PRIMEIRO="$a" ;;
      esac
      REST+=("$a")
    done
    [ "$ESPERA" = 0 ] || recusa "git $SUB: falta o valor da última opção"
    case "$SUB" in
      branch|tag) [ "$POSICIONAL" = 0 ] || [ "$LISTA" = 1 ] || recusa "git $SUB com argumento posicional cria ref (usar --list)" ;;
      remote) [ -z "$PRIMEIRO" ] || [ "$PRIMEIRO" = get-url ] || recusa "git remote $PRIMEIRO (só get-url; show usa a rede)" ;;
    esac
    # Neutraliza, via -c, o que o config do repositório pode mandar executar: core.fsmonitor, diff.external,
    # log.showSignature (gpg.program) e todos os filter.<nome>.clean|smudge|process que o config definir
    # (descobertos, não enumerados). diff.ignoreSubmodules=all impede status/diff de entrar nos submódulos, cujo
    # config próprio (filtros, fsmonitor) não é neutralizado: CUSTO, alterações dentro de um submódulo deixam de
    # contar para o veredicto (um submódulo é código de terceiros, a fonte não confiável que esta guarda contém).
    GITBASE=(git -c core.fsmonitor= -c diff.external= -c log.showSignature=false -c diff.ignoreSubmodules=all)
    while IFS= read -r k; do
      [ -n "$k" ] || continue
      case "$k" in *=*) recusa "git: chave de filtro com '=' no nome" ;; esac
      GITBASE+=(-c "$k=")
    done < <(git config --includes --name-only --get-regexp '^filter\..*\.(clean|smudge|process)$' 2>/dev/null)
    case "$SUB" in
      log|show|diff) CMD=("${GITBASE[@]}" "$SUB" --no-ext-diff --no-textconv ${REST[@]+"${REST[@]}"}) ;;
      *) CMD=("${GITBASE[@]}" "$SUB" ${REST[@]+"${REST[@]}"}) ;;
    esac ;;
  curl)
    REST=(); i=0; N=${#ARGS[@]}
    while [ "$i" -lt "$N" ]; do
      a="${ARGS[$i]}"; i=$((i+1))
      case "$a" in
        -s|--silent|-f|--fail|-I|--head|-L|--location) ;;
        -m|--max-time|--connect-timeout)
          v="${ARGS[$i]:-}"; i=$((i+1))
          case "$v" in ''|*[!0-9]*) recusa "curl: $a exige um número" ;; esac
          REST+=("$a" "$v"); continue ;;
        --*) recusa "curl: opção '$a' fora da allowlist" ;;
        -?*) case "${a#-}" in *[!sfIL]*) recusa "curl: opção '$a' fora da allowlist" ;; esac ;;
      esac
      REST+=("$a")
    done
    # -q primeiro ignora ~/.curlrc; -s -m <timeout> vêm no fim para vencerem qualquer -m do chamador
    CMD=(curl -q ${REST[@]+"${REST[@]}"} -s -m "$TMO") ;;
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
