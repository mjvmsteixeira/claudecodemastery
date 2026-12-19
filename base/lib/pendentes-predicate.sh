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
#   git: só grep, diff, ls-files e rev-parse — os quatro subcomandos que respondem por exit code (achou/não achou,
#     há/não há diferença, o caminho está/não está no índice, a ref resolve/não resolve). log, show, status, tag,
#     branch e remote saíram: o stdout é descartado, logo só valiam pelo que imprimiam, e eram o único sítio onde
#     o config do repositório varrido mandava o git correr um programa — por flag (--format=%G?) ou sem flag
#     nenhuma (log.showSignature, format.pretty=%G?, tag.sort/branch.sort=signature:grade → gpg.program). Sem
#     subcomandos que formatem ou ordenem refs não há onde esses gatilhos actuem, nem os de hoje nem os da próxima
#     versão do git: a família fecha por construção, não por lista. Flags por allowlist exacta de cada subcomando
#     (o git aceita prefixos únicos de opção, uma denylist não fecha a classe). Neutralizado via -c, para o que
#     estes quatro ainda lêem do config: core.fsmonitor=, diff.external= e um filter.<nome>.clean|smudge|process=
#     por cada um que o config definir — descobertos com git config, não enumerados, porque o nome é de quem
#     escreve o config (nome com '=' é recusado: o -c parte a chave no primeiro '='). diff leva --no-ext-diff
#     --no-textconv. diff.ignoreSubmodules=all mantém diff e ls-files fora dos submódulos, que releem o seu
#     próprio config; CUSTO: alterações dentro de um submódulo deixam de contar para o veredicto. E
#     GIT_NO_LAZY_FETCH=1 no ambiente, porque nem tudo se desliga por -c: num repositório com promisor
#     configurado, nomear um objecto que não está em disco leva o git a contactar o remoto e a correr
#     core.sshCommand pela shell — atinge diff, grep e rev-parse, e `rev-parse --verify -q <sha>^{commit}` sai
#     com 1, ou seja, o veredicto seria `fechado` depois de o programa já ter corrido. CUSTO: num partial clone
#     legítimo, um predicado que nomeie um objecto ainda não descarregado dá `indeterminado` em vez de o ir
#     buscar — para um predicado read-only, não ir à rede é a resposta certa.
#   curl: allowlist -s -f -I -L (também em cluster, se todas as letras forem destas) -m N --connect-timeout N e longas
#     equivalentes; resto recusado; -q primeiro; força -s -f -m <timeout> no fim (o -f para que um 404 seja `indeterminado` e não um veredicto).
#   Recusados em todos os elementos: ; & | > < ` $( ${ newline, qualquer $ e um ~ inicial (não há shell que os
#     expanda: chegariam literais ao comando e um ficheiro existente daria `fechado`), e argv com mais de 12.
# --timeout: segundos, default 10. Usa timeout/gtimeout; sem eles, um perl que faz TERM e, 1 s depois, KILL (como timeout -k 1). A descoberta de filtros corre
#   sob o mesmo mecanismo — um include.path a apontar para um fifo pendura o git config para sempre — e o que ela
#   gastar sai do prazo do comando, para que --timeout N seja o total e não N por etapa. Descoberta pendurada,
#   git em falta ou config ilegível dão `indeterminado`, nunca um veredicto com filtros por neutralizar.
#   PENDENTES_PREDICATE_TIMEOUT_IMPL=perl força o fallback perl (existe só para os testes exercitarem os dois caminhos).
set -uo pipefail

uso() { echo "uso: pendentes-predicate.sh --meaning open-on-success|open-on-failure [--timeout N] [--project-root <dir>] -- <comando> [args…]" >&2; exit 2; }
recusa() { echo "pendentes-predicate: recusado: $1" >&2; exit 2; }

# Flags permitidas por subcomando git, por igualdade exacta: o parse-options do git aceita prefixos únicos
# (--open-f=...), por isso uma lista de recusas não fecha a classe. O número em --short=N é validado.
git_flag_ok() {
  local v
  case "$1:$2" in
    rev-parse:--short=*) v="${2#--short=}"; case "$v" in ''|*[!0-9]*) return 1 ;; esac; return 0 ;;
    grep:-q|grep:-i|grep:-n|grep:-l|grep:-c|grep:-w|grep:-F|grep:-E|grep:-v|grep:-e) return 0 ;;
    grep:--quiet|grep:--ignore-case|grep:--line-number|grep:--files-with-matches|grep:--count|grep:--word-regexp|grep:--fixed-strings|grep:--extended-regexp|grep:--invert-match) return 0 ;;
    diff:-p|diff:--stat|diff:--numstat|diff:--name-only|diff:--name-status|diff:--quiet|diff:--exit-code|diff:--cached|diff:-z|diff:--no-ext-diff|diff:--no-textconv) return 0 ;;
    ls-files:--error-unmatch|ls-files:--cached|ls-files:--others|ls-files:--exclude-standard|ls-files:--modified|ls-files:--deleted|ls-files:-z) return 0 ;;
    rev-parse:--verify|rev-parse:-q|rev-parse:--quiet|rev-parse:--abbrev-ref|rev-parse:--short|rev-parse:--is-inside-work-tree|rev-parse:--show-toplevel|rev-parse:--git-dir) return 0 ;;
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
  # shellcheck disable=SC2016 # aspas simples deliberadas: os padrões são os caracteres literais $( e ${
  case "$a" in
    *';'*|*'&'*|*'|'*|*'>'*|*'<'*|*'`'*|*'$('*|*'${'*|*"$NL"*|*"$CR"*)
      recusa "metacarácter de shell no argumento '$a'" ;;
    '~'*|*'$'*)
      # Sem shell não há quem expanda: `~/x` e `$HOME/x` chegavam literais ao comando e um ficheiro que existe
      # dava `fechado`, isto é, um veredicto errado em silêncio. Recusa visível em vez disso.
      recusa "o til e as variáveis não expandem (corre sem shell): usa um caminho absoluto, sem '~' nem '\$' — em '$a'" ;;
  esac
done

# Mecanismo de prazo, resolvido uma vez: serve o comando e a descoberta de filtros do ramo git.
TO=""; PERL=""
[ "${PENDENTES_PREDICATE_TIMEOUT_IMPL:-}" = perl ] || TO="$(command -v timeout || command -v gtimeout || true)"
[ -n "$TO" ] || PERL="$(command -v perl || true)"
exige_prazo() { [ -n "$TO" ] || [ -n "$PERL" ] || { echo "pendentes-predicate: nem timeout nem perl no PATH" >&2; exit 3; }; }
# com_prazo <segundos> <cmd…> — stdin fechado; stdout e stderr ficam a cargo de quem chama.
com_prazo() {
  local s="$1"; shift
  if [ -n "$TO" ]; then
    "$TO" -k 1 "$s" "$@" </dev/null
  else
    # Equivalente do `timeout -k 1`: no prazo, TERM ao grupo do filho; passado 1 s, KILL (que não se ignora).
    # Um simples `alarm` + exec só entregava SIGALRM, e um comando que o ignore (ou o apanhe) pendurava o lançador.
    # shellcheck disable=SC2016 # o programa perl vai em aspas simples de propósito
    "$PERL" -e 'use POSIX (); $t = shift; $p = fork; defined $p or exit 126;
      if (!$p) { setpgrp(0, 0); exec {$ARGV[0]} @ARGV; POSIX::_exit($!{ENOENT} ? 127 : 126) }
      $SIG{ALRM} = sub { die "prazo\n" };
      eval { alarm $t; waitpid($p, 0); alarm 0; 1 } or do {
        kill "-TERM", $p;
        eval { alarm 1; waitpid($p, 0); alarm 0; 1 } or do { kill "-KILL", $p; waitpid($p, 0) };
        exit 124 };
      $c = $?; exit($c & 127 ? 128 + ($c & 127) : $c >> 8)' "$s" "$@" </dev/null
  fi
}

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
      grep|diff|ls-files|rev-parse) ;;
      *) recusa "git: subcomando '$SUB' fora da allowlist (só grep, diff, ls-files e rev-parse respondem por exit code)" ;;
    esac
    REST=(); FIM=0; ESPERA=0; i=0
    for a in "${ARGS[@]}"; do
      i=$((i+1)); [ "$i" = 1 ] && continue
      if [ "$ESPERA" = 1 ]; then ESPERA=0; REST+=("$a"); continue; fi
      if [ "$FIM" = 1 ]; then REST+=("$a"); continue; fi
      case "$a" in
        --) FIM=1 ;;
        -*)
          git_flag_ok "$SUB" "$a" || recusa "git $SUB: opção '$a' fora da allowlist"
          case "$SUB:$a" in grep:-e) ESPERA=1 ;; esac ;;
      esac
      REST+=("$a")
    done
    [ "$ESPERA" = 0 ] || recusa "git $SUB: falta o valor da última opção"
    # Lazy fetch de promisor: um objecto em falta leva o git a contactar o remoto e a correr core.sshCommand
    # pela shell. Não há chave -c que o desligue — é só variável de ambiente.
    export GIT_NO_LAZY_FETCH=1
    # Descoberta dos filtros definidos no config, com prazo: um include.path a apontar para um fifo pendura o
    # git config para sempre, e sem prazo furava o contrato por baixo — nem veredicto nem exit code.
    exige_prazo
    FILTROS="$(com_prazo "$TMO" git config --includes --name-only --get-regexp '^filter\..*\.(clean|smudge|process)$' 2>/dev/null)"
    case "$?" in
      0|1) ;;                           # 0 = há chaves, 1 = não há nenhuma
      *) echo indeterminado; exit 0 ;;   # pendurada, git em falta ou config ilegível
    esac
    # Neutraliza o que estes quatro ainda lêem do config e manda correr (detalhe e custo no cabeçalho).
    GITBASE=(git -c core.fsmonitor= -c diff.external= -c diff.ignoreSubmodules=all)
    while IFS= read -r k; do
      [ -n "$k" ] || continue
      case "$k" in *=*) recusa "git: chave de filtro com '=' no nome" ;; esac
      GITBASE+=(-c "$k=")
    done < <(printf '%s\n' "$FILTROS")
    case "$SUB" in
      diff) CMD=("${GITBASE[@]}" diff --no-ext-diff --no-textconv ${REST[@]+"${REST[@]}"}) ;;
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
        -?*) case "${a#-}" in *[!sfIL]*) recusa "curl: opção '$a' fora da allowlist" ;; esac ;;
      esac
      REST+=("$a")
    done
    # -q primeiro ignora ~/.curlrc; -s -f -m <timeout> vêm no fim para vencerem qualquer -m do chamador.
    # -f forçado (e não recusado): sem ele um 404 sai com 0 e dá `aberto`/`fechado` por causa de uma página de
    # erro, e a grafia que o spec recomenda (`curl -s -m 3`) é a que o dispensa. Forçar corrige essa grafia em vez
    # de a rejeitar; só HTTP >= 400 passa a dar exit 22 (`indeterminado`).
    CMD=(curl -q ${REST[@]+"${REST[@]}"} -s -f -m "$TMO") ;;
  *.sh)
    [ -n "$ROOT" ] || recusa "$VERBO: .sh sem --project-root"
    case "$VERBO" in */*) ;; *) recusa "$VERBO: .sh sem caminho" ;; esac
    case "/$VERBO/" in */../*) recusa "$VERBO: caminho com '..'" ;; esac
    [ -d "$ROOT" ] || recusa "--project-root '$ROOT' não é directório"
    [ -L "$VERBO" ] && recusa "$VERBO: symlink"
    [ -f "$VERBO" ] || recusa "$VERBO: não é ficheiro regular"
    [ -x "$VERBO" ] || recusa "$VERBO: não é executável"
    RAIZ="$(cd "$ROOT" 2>/dev/null && pwd -P)" || recusa "--project-root '$ROOT' ilegível"
    # Precondição da comparação abaixo: com RAIZ vazia o padrão "$RAIZ"/* vira /* e casa com qualquer caminho.
    [ -n "$RAIZ" ] || recusa "--project-root '$ROOT' não resolve para um caminho"
    DIR="$(cd "$(dirname "$VERBO")" 2>/dev/null && pwd -P)" || recusa "$VERBO: directório ilegível"
    RESOLVIDO="$DIR/$(basename "$VERBO")"
    case "$RESOLVIDO" in "$RAIZ"/*) ;; *) recusa "$VERBO: fora do projecto $RAIZ" ;; esac
    CMD=("$RESOLVIDO" ${ARGS[@]+"${ARGS[@]}"}) ;;
  *) recusa "verbo '$VERBO' fora da allowlist" ;;
esac

# O que a descoberta de filtros gastou sai do prazo do comando (SECONDS conta desde o arranque do script).
RESTA=$((TMO - SECONDS)); [ "$RESTA" -ge 1 ] || RESTA=1
exige_prazo
com_prazo "$RESTA" "${CMD[@]}" >/dev/null 2>&1; rc=$?

# test/[ : exit 1 também sai de um ficheiro que não se consegue ver (directório sem x). Isso não é «não existe».
# Se um antepassado do último caminho existe e não é atravessável, o veredicto é `indeterminado`; se um falta, a ausência é real.
if [ "$rc" -le 1 ] && { [ "$VERBO" = test ] || [ "$VERBO" = '[' ]; }; then
  ULT=""
  for a in ${ARGS[@]+"${ARGS[@]}"}; do [ "$a" = ']' ] || ULT="$a"; done
  case "$ULT" in
    */*)
      case "$ULT" in /*) D="$ULT" ;; *) D="$PWD/$ULT" ;; esac
      # De cima para baixo: um componente que não existe torna a ausência real (nada abaixo existe), e um
      # directório que existe e não se atravessa esconde tudo o que está abaixo. Debaixo para cima, o primeiro
      # `-x` falso não diz qual dos dois estados encontrou.
      Q="${D%/*}"; Q="${Q#/}"; D=""
      while [ -n "$Q" ]; do
        c="${Q%%/*}"; case "$Q" in */*) Q="${Q#*/}" ;; *) Q="" ;; esac
        [ -n "$c" ] || continue
        D="$D/$c"
        [ -e "$D" ] || break
        if [ -d "$D" ] && [ ! -x "$D" ]; then echo indeterminado; exit 0; fi
      done ;;
  esac
fi

case "$rc" in
  0) [ "$MEANING" = open-on-success ] && echo aberto || echo fechado ;;
  1) [ "$MEANING" = open-on-success ] && echo fechado || echo aberto ;;
  *) echo indeterminado ;;
esac
exit 0
