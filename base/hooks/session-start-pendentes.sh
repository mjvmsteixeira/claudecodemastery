#!/usr/bin/env bash
# SessionStart hook assíncrono (prumo-base · prumo-pendentes)
#
# Alimenta o ledger de pendentes sem ninguém se lembrar dele: varre as transcrições do projecto
# (incrementalmente) e, havendo candidatos novos ou por triar, emite JSON em stdout:
#   {"hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":
#     "prumo-pendentes: N candidatos novos nesta varredura, M por triar no total — /prumo-pendentes"}}
# O hook é `"async": true` (hooks.json): não bloqueia o arranque. A saída não é mostrada ao utilizador;
# chega ao modelo na volta de conversa seguinte, e o Claude Code não a reentrega se for igual à última.
# Nunca olha para a sessão em que corre (`--exclude-session` com o id do payload; sem id, vale a exclusão
# por mtime < 120 s do próprio scan). Não chama modelo; só escreve em ~/.prumo/pendentes/ (mais um tmp que apaga no fim).
#
# Nunca falha a sessão: qualquer erro sai 0 (quando muito, uma linha em stderr).
# Como a plataforma não impõe `timeout` a hooks em segundo plano, o orçamento interno é a única rede contra um
# processo que nunca termina: `timeout`/`gtimeout` (ou perl) sobre cada comando, com o tempo que sobra do total.
# Sem nenhum deles corre na mesma, sem prazo, e di-lo em stderr.
#
# Variáveis (opcionais):
#   PRUMO_PENDENTES_HOOK=0              desliga o hook
#   PRUMO_PENDENTES_HOOK_ORCAMENTO=<s>  orçamento em segundos inteiros (default 120; 0 = não corre; sobretudo para os testes)
#
# Ordem do fluxo incremental (não negociável): state → scan --state/--state-out → append → e SÓ SE o append
# imprimiu um número, state --write. O que decide é esse número, não o exit: o exit 1 do append é sucesso parcial
# (houve linhas recusadas, as outras entraram) e uma recusa determinista repetir-se-ia em cada sessão.
# Sem número (p. ex. o exit 4 do trinco) os itens não entraram: não se grava o estado, para a próxima os reler.
# Os comandos que escrevem (append, state --write) só arrancam com orçamento por gastar; os de leitura têm o piso de 1 s.
# Sem `-e` de propósito: um comando falhado sai 0 em silêncio, não mata o hook.
set -uo pipefail

[ "${PRUMO_PENDENTES_HOOK:-1}" = 0 ] && exit 0

command -v jq >/dev/null 2>&1 || { echo "prumo-pendentes: sem jq no PATH, a captura de pendentes não correu" >&2; exit 0; }

ORC="${PRUMO_PENDENTES_HOOK_ORCAMENTO:-120}"
case "$ORC" in ''|*[!0-9]*) ORC=120;; esac
[ "$ORC" -gt 0 ] || exit 0

LIB="${CLAUDE_PLUGIN_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}/lib"
EVENT=$(cat 2>/dev/null || echo '{}')
get_field() { printf '%s' "$EVENT" | jq -r "$1 // empty" 2>/dev/null; }
CWD="$(get_field .cwd)"; CWD="${CWD:-${CLAUDE_PROJECT_DIR:-$PWD}}"
SID="$(get_field .session_id)"

TO="$(command -v timeout || command -v gtimeout || true)"
PERL=""; [ -n "$TO" ] || PERL="$(command -v perl || true)"
[ -n "$TO" ] || [ -n "$PERL" ] || echo "prumo-pendentes: nem timeout nem perl no PATH, a varredura corre sem prazo" >&2

# prazo <cmd…> — corre o comando com o que resta do orçamento (mínimo 1 s); stdin e stdout herdados.
prazo() {
  local s=$(( ORC - SECONDS )); [ "$s" -ge 1 ] || s=1
  if [ -n "$TO" ]; then
    "$TO" -k 1 "$s" "$@"
  elif [ -n "$PERL" ]; then
    # Equivalente do `timeout -k 1`: no prazo, TERM ao grupo do filho; passado 1 s, KILL (que não se ignora).
    # shellcheck disable=SC2016 # o programa perl vai em aspas simples de propósito
    "$PERL" -e 'use POSIX (); $t = shift; $p = fork; defined $p or exit 126;
      if (!$p) { setpgrp(0, 0); exec {$ARGV[0]} @ARGV; POSIX::_exit($!{ENOENT} ? 127 : 126) }
      $SIG{ALRM} = sub { die "prazo\n" };
      eval { alarm $t; waitpid($p, 0); alarm 0; 1 } or do {
        kill "-TERM", $p;
        eval { alarm 1; waitpid($p, 0); alarm 0; 1 } or do { kill "-KILL", $p; waitpid($p, 0) };
        exit 124 };
      $c = $?; exit($c & 127 ? 128 + ($c & 127) : $c >> 8)' "$s" "$@"
  else
    "$@"
  fi
}
LG() { prazo "$BASH" "$LIB/pendentes-ledger.sh" "$@"; }
# com_orcamento — falha (com uma linha em stderr) se o orçamento acabou. Guarda dos comandos que escrevem: o piso de 1 s
# do `prazo` serve a leitura; num `append` mataria a escrita a meio, e um bloco truncado regista o id e nunca mais é
# anexado (perda permanente e silenciosa). Não arrancar não perde nada: o estado não foi gravado e a sessão seguinte relê.
com_orcamento() {
  [ $(( ORC - SECONDS )) -ge 1 ] && return 0
  echo "prumo-pendentes: orçamento esgotado, a escrita fica para a próxima sessão" >&2; return 1
}

TMP="$(mktemp -d 2>/dev/null)" || exit 0
trap 'rm -rf "$TMP"' EXIT

EXCL=(); [ -n "$SID" ] && EXCL=(--exclude-session "$SID")
LG state --cwd "$CWD" > "$TMP/estado" 2>/dev/null || : > "$TMP/estado"
prazo "$BASH" "$LIB/pendentes-scan.sh" --cwd "$CWD" ${EXCL[@]+"${EXCL[@]}"} --state "$TMP/estado" --state-out "$TMP/estado-novo" \
  > "$TMP/scan" 2>/dev/null </dev/null || exit 0

com_orcamento || exit 0
NOVOS="$(LG append --cwd "$CWD" < "$TMP/scan" 2>"$TMP/append-err")"; RC=$?
case "$NOVOS" in ''|*[!0-9]*) exit 0;; esac
[ "$RC" = 0 ] || echo "prumo-pendentes: o append recusou algumas linhas (exit $RC); as restantes entraram" >&2
[ -s "$TMP/estado-novo" ] && com_orcamento && { LG state --cwd "$CWD" --write < "$TMP/estado-novo" >/dev/null 2>&1 || true; }

TOTAL="$(LG read --cwd "$CWD" 2>/dev/null | awk -F'\t' '$2 == "por-triar"' | wc -l | tr -d ' ')"
case "$TOTAL" in ''|*[!0-9]*) TOTAL=0;; esac
[ "$NOVOS" -gt 0 ] || [ "$TOTAL" -gt 0 ] || exit 0

jq -nc --arg t "prumo-pendentes: $NOVOS candidatos novos nesta varredura, $TOTAL por triar no total — /prumo-pendentes" \
  '{hookSpecificOutput: {hookEventName: "SessionStart", additionalContext: $t}}'
exit 0
