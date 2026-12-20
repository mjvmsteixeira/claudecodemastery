#!/usr/bin/env bash
# SessionStart hook (prumo-base · prumo-pendentes)
#
# Alimenta o ledger de pendentes sem ninguém se lembrar dele: varre as transcrições do projecto
# (incrementalmente) e, se há candidatos novos, imprime UMA linha:
#   prumo: N candidatos novos a pendente por triar — /prumo-pendentes
# Nunca olha para a sessão em que corre (id do payload; sem ele, a transcrição mais recente da pasta),
# não chama modelo e só escreve em ~/.prumo/pendentes/ (mais um tmp que apaga no fim).
#
# Nunca falha a sessão: qualquer erro sai 0 (quando muito, uma linha em stderr). Orçamento total de 2 s;
# esgotá-lo é sair em silêncio. Sem `timeout`/`gtimeout` nem `perl` não há como impor o orçamento, por isso
# não varre (e diz porquê em stderr: um hook que não captura nada em silêncio é o defeito que isto apanha).
#
# Variáveis (opcionais):
#   PRUMO_PENDENTES_HOOK=0              desliga o hook
#   PRUMO_PENDENTES_HOOK_ORCAMENTO=<s>  orçamento em segundos (default 2; 0 = não corre; existe sobretudo para os testes)
#
# Ordem do fluxo incremental (não negociável): state → scan --state/--state-out → append → e SÓ SE o append
# correu bem, state --write. Gravar o estado antes perde os itens para sempre.
# Sem `-e` de propósito: um comando falhado sai 0 em silêncio, não mata o hook.
set -uo pipefail

[ "${PRUMO_PENDENTES_HOOK:-1}" = 0 ] && exit 0

LIB="${CLAUDE_PLUGIN_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}/lib"

corpo() {
  local cwd="$PENDENTES_HOOK_CWD" sid="$PENDENTES_HOOK_SID" d="$PENDENTES_HOOK_TMP"
  local pasta novos
  if [ -z "$sid" ]; then
    pasta="${HOME}/.claude/projects/$(printf '%s' "$cwd" | sed 's/[^A-Za-z0-9]/-/g')"
    local f recente=""
    for f in "$pasta"/*.jsonl; do [ -f "$f" ] && { [ -z "$recente" ] || [ "$f" -nt "$recente" ]; } && recente="$f"; done
    sid="$(basename "${recente:-}" .jsonl)"
  fi
  local excl=(); [ -n "$sid" ] && excl=(--exclude-session "$sid")
  "$BASH" "$LIB/pendentes-ledger.sh" state --cwd "$cwd" > "$d/estado" 2>/dev/null || : > "$d/estado"
  "$BASH" "$LIB/pendentes-scan.sh" --cwd "$cwd" ${excl[@]+"${excl[@]}"} --state "$d/estado" --state-out "$d/estado-novo" \
    > "$d/scan" 2>/dev/null || exit 0
  novos="$("$BASH" "$LIB/pendentes-ledger.sh" append --cwd "$cwd" < "$d/scan" 2>/dev/null)" || exit 0
  [ -s "$d/estado-novo" ] && { "$BASH" "$LIB/pendentes-ledger.sh" state --cwd "$cwd" --write < "$d/estado-novo" >/dev/null 2>&1 || true; }
  case "$novos" in ''|*[!0-9]*|0) ;; *) echo "prumo: $novos candidatos novos a pendente por triar — /prumo-pendentes";; esac
  exit 0
}

if [ "${1:-}" = --corpo ]; then corpo; fi

command -v jq >/dev/null 2>&1 || { echo "prumo-pendentes: sem jq no PATH, a captura de pendentes não correu" >&2; exit 0; }

ORC="${PRUMO_PENDENTES_HOOK_ORCAMENTO:-2}"
case "$ORC" in ''|*[!0-9.]*) ORC=2;; esac
case "$ORC" in 0|0.0|0.00) exit 0;; esac

EVENT=$(cat 2>/dev/null || echo '{}')
get_field() { printf '%s' "$EVENT" | jq -r "$1 // empty" 2>/dev/null; }
CWD="$(get_field .cwd)"; CWD="${CWD:-${CLAUDE_PROJECT_DIR:-$PWD}}"
SID="$(get_field .session_id)"

TO="$(command -v timeout || command -v gtimeout || true)"
PERL=""; [ -n "$TO" ] || PERL="$(command -v perl || true)"
if [ -z "$TO" ] && [ -z "$PERL" ]; then
  echo "prumo-pendentes: nem timeout nem perl no PATH, sem como impor o orçamento de ${ORC} s; a captura de pendentes não correu" >&2
  exit 0
fi

TMP="$(mktemp -d 2>/dev/null)" || exit 0
trap 'rm -rf "$TMP"' EXIT
export PENDENTES_HOOK_CWD="$CWD" PENDENTES_HOOK_SID="$SID" PENDENTES_HOOK_TMP="$TMP"

# O corpo corre num filho, sob prazo (o mesmo mecanismo do pendentes-predicate.sh, mas sem exit 3: aqui nada falha a sessão).
if [ -n "$TO" ]; then
  "$TO" -k 1 "$ORC" "$BASH" "${BASH_SOURCE[0]}" --corpo </dev/null 2>/dev/null
else
  # shellcheck disable=SC2016 # o programa perl vai em aspas simples de propósito
  "$PERL" -e 'use POSIX (); $t = shift; $p = fork; defined $p or exit 126;
    if (!$p) { setpgrp(0, 0); exec {$ARGV[0]} @ARGV; POSIX::_exit($!{ENOENT} ? 127 : 126) }
    $SIG{ALRM} = sub { die "prazo\n" };
    eval { alarm $t; waitpid($p, 0); alarm 0; 1 } or do {
      kill "-TERM", $p;
      eval { alarm 1; waitpid($p, 0); alarm 0; 1 } or do { kill "-KILL", $p; waitpid($p, 0) };
      exit 124 };
    $c = $?; exit($c & 127 ? 128 + ($c & 127) : $c >> 8)' "$ORC" "$BASH" "${BASH_SOURCE[0]}" --corpo </dev/null 2>/dev/null
fi
exit 0
