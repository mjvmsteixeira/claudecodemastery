#!/usr/bin/env bash
# Teste de base/lib/pendentes-delta.sh e do estado `caducado` do ledger, com HOME apontado a um tmp.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DELTA="$HERE/../lib/pendentes-delta.sh"
LEDGER="$HERE/../lib/pendentes-ledger.sh"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
T="$(cd "$T" && pwd -P)"
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); echo "  ok   $1"; }
bad() { FAIL=$((FAIL+1)); echo "  FAIL $1"; }
REAL_ANTES="$(ls -la "$HOME/.prumo/pendentes" 2>&1)"; REAL_HOME="$HOME"
export HOME="$T/home"; mkdir -p "$HOME"
tsv() { printf '%s\t%s\t—\t—\ttítulo\n' "$@"; }

# Delta
tsv p-000001 por-triar p-000002 aberto p-000003 aberto p-000004 resolvido p-000005 descartado p-000006 aberto > "$T/a"
tsv p-000001 aberto p-000002 resolvido p-000003 caducado p-000004 aberto p-000005 aberto p-000006 aberto p-000007 por-triar > "$T/d"
r="$(bash "$DELTA" "$T/a" "$T/d")"
[ "$r" = "antes=6 agora=7 novos=1 sairam=0 resolveram=1 caducaram=1 descartaram=0 reabriram=2 por_triar=1 abertos=4 resolvidos=1 caducados=1 descartados=0 mudou=1" ] && ok "delta: novos, resolveram, caducaram, reabriram" || bad "delta: $r"
r="$(bash "$DELTA" "$T/a" "$T/a")"
case "$r" in *"novos=0 sairam=0 resolveram=0 caducaram=0 descartaram=0 reabriram=0"*"mudou=0") ok "dois instantâneos iguais: mudou=0";; *) bad "iguais: $r";; esac
tsv p-000001 aberto p-000002 aberto > "$T/c"; tsv p-000001 aberto > "$T/e"
r="$(bash "$DELTA" "$T/c" "$T/e")"
case "$r" in *"sairam=1"*"mudou=1") ok "item que saiu do ledger conta como mudança";; *) bad "sairam: $r";; esac
tsv p-000001 aberto p-000002 aberto > "$T/f"; tsv p-000001 aberto p-000002 descartado > "$T/g"
r="$(bash "$DELTA" "$T/f" "$T/g")"
case "$r" in *"descartaram=1"*"mudou=1") ok "descartaram";; *) bad "descartaram: $r";; esac
: > "$T/vazio"
r="$(bash "$DELTA" "$T/vazio" "$T/f")"
case "$r" in "antes=0 agora=2 novos=2"*) ok "antes vazio: tudo é novo";; *) bad "antes vazio: $r";; esac
r="$(bash "$DELTA" "$T/inexistente" "$T/vazio")"
case "$r" in "antes=0 agora=0 novos=0"*"mudou=0") ok "ficheiros em falta contam como vazios";; *) bad "em falta: $r";; esac
tsv p-000001 aberto > "$T/h"; tsv p-000001 aberto > "$T/i"
r="$(bash "$DELTA" "$T/h" "$T/i")"; [ "$(printf '%s' "$r" | wc -l | tr -d ' ')" = 0 ] && ok "saída numa linha" || bad "saída em várias linhas"
bash "$DELTA" "$T/h" >/dev/null 2>&1; [ "$?" = 2 ] && ok "um só argumento: exit 2" || bad "exit sem segundo argumento"
tsv p-000001 aberto p-000002 aberto p-000003 aberto > "$T/j"; : > "$T/k"
r="$(bash "$DELTA" "$T/j" "$T/k")"
case "$r" in *"sairam=3"*"mudou=1") ok "ledger esvaziado: sairam=3";; *) bad "esvaziado: $r";; esac

# `caducado` no ledger
CWD="$T/proj"; mkdir -p "$CWD"
b64() { printf '%s' "$1" | base64 | tr -d '\n'; }
printf 's1\t2026-08-01\tassistant\t%s\n' "$(b64 'O certificado expira a 19 de Agosto')" | bash "$LEDGER" append --cwd "$CWD" >/dev/null
L="$(bash "$LEDGER" path --cwd "$CWD")"
I="$(bash "$LEDGER" read --cwd "$CWD" | cut -f1)"
cp "$L" "$T/pre"
printf '%s\testado\tcaducado\n' "$I" | bash "$LEDGER" merge --cwd "$CWD" >/dev/null 2>"$T/e1"; rc=$?
[ "$rc" = 2 ] && cmp -s "$L" "$T/pre" && [ ! -e "$L.anterior" ] && ok "caducado sem prazo: recusado (exit 2), ficheiro intacto" || bad "caducado sem prazo (rc=$rc)"
grep -q -- '- prazo: <data>' "$T/e1" && grep -q 'mesmo lote' "$T/e1" && ok "recusa diz onde escrever o prazo" || bad "recusa sem saída: $(cat "$T/e1")"
printf '%s\testado\tcaducado\n%s\tprazo\t   \n' "$I" "$I" | bash "$LEDGER" merge --cwd "$CWD" >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] && cmp -s "$L" "$T/pre" && ok "prazo só com espaços não conta" || bad "prazo vazio aceite (rc=$rc)"
n="$(printf '%s\testado\tcaducado\n%s\tprazo\t2026-08-19\n' "$I" "$I" | bash "$LEDGER" merge --cwd "$CWD" 2>"$T/e2")"
[ "$n" = 1 ] && grep -q '^- prazo: 2026-08-19$' "$L" && [ "$(bash "$LEDGER" read --cwd "$CWD" | cut -f2)" = caducado ] && ok "caducado com prazo no mesmo lote: passa, '- prazo:' gravado" || bad "caducado com prazo (n=$n, $(cat "$T/e2"))"
n="$(printf '%s\tclasse\tcompromisso\n' "$I" | bash "$LEDGER" merge --cwd "$CWD")"
[ "$n" = 1 ] && ok "caducado com prazo já gravado aceita outros campos" || bad "prazo existente ignorado (n=$n)"
printf '%s\testado\testranho\n' "$I" | bash "$LEDGER" merge --cwd "$CWD" >/dev/null 2>&1; [ "$?" = 2 ] && ok "estado desconhecido continua recusado" || bad "estado desconhecido aceite"

[ "$(ls -la "$REAL_HOME/.prumo/pendentes" 2>&1)" = "$REAL_ANTES" ] && ok "ledger real intocado" || bad "ledger real alterado"
echo "$PASS ok, $FAIL falhas"
[ "$FAIL" = 0 ]
