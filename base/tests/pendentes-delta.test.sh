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
[ "$r" = "antes=6 agora=7 novos=1 novos_abertos=0 sairam=0 triados=1 regrediram=0 resolveram=1 caducaram=1 descartaram=0 reabriram=2 promoveram=0 por_triar=1 abertos=4 resolvidos=1 caducados=1 descartados=0 promovidos=0 mudou=1" ] && ok "delta: novos, resolveram, caducaram, reabriram" || bad "delta: $r"
r="$(bash "$DELTA" "$T/a" "$T/a")"
case "$r" in *"novos=0 novos_abertos=0 sairam=0 triados=0 regrediram=0 resolveram=0 caducaram=0 descartaram=0 reabriram=0"*"mudou=0") ok "dois instantâneos iguais: mudou=0";; *) bad "iguais: $r";; esac
tsv p-000001 aberto p-000002 aberto > "$T/c"; tsv p-000001 aberto > "$T/e"
r="$(bash "$DELTA" "$T/c" "$T/e")"
case "$r" in *"sairam=1"*"mudou=1") ok "item que saiu do ledger conta como mudança";; *) bad "sairam: $r";; esac
tsv p-000001 aberto p-000002 aberto > "$T/f"; tsv p-000001 aberto p-000002 descartado > "$T/g"
r="$(bash "$DELTA" "$T/f" "$T/g")"
case "$r" in *"descartaram=1"*"mudou=1") ok "descartaram";; *) bad "descartaram: $r";; esac
: > "$T/vazio"
r="$(bash "$DELTA" "$T/vazio" "$T/f")"
case "$r" in "antes=0 agora=2 novos=2 novos_abertos=2"*) ok "antes vazio: tudo é novo";; *) bad "antes vazio: $r";; esac
r="$(bash "$DELTA" "$T/inexistente" "$T/vazio")"
case "$r" in "antes=0 agora=0 novos=0"*"mudou=0") ok "ficheiros em falta contam como vazios";; *) bad "em falta: $r";; esac
tsv p-000001 aberto > "$T/h"; tsv p-000001 aberto > "$T/i"
r="$(bash "$DELTA" "$T/h" "$T/i")"; [ "$(printf '%s' "$r" | wc -l | tr -d ' ')" = 0 ] && ok "saída numa linha" || bad "saída em várias linhas"
bash "$DELTA" "$T/h" >/dev/null 2>&1; [ "$?" = 2 ] && ok "um só argumento: exit 2" || bad "exit sem segundo argumento"
tsv p-000001 aberto p-000002 aberto p-000003 aberto > "$T/j"; : > "$T/k"
r="$(bash "$DELTA" "$T/j" "$T/k")"
case "$r" in *"sairam=3"*"mudou=1") ok "ledger esvaziado: sairam=3";; *) bad "esvaziado: $r";; esac

# A triagem conta: três por-triar que passam a aberto não são «nada mudou»
tsv p-000001 por-triar p-000002 por-triar p-000003 por-triar > "$T/t1"; tsv p-000001 aberto p-000002 aberto p-000003 aberto > "$T/t2"
r="$(bash "$DELTA" "$T/t1" "$T/t2")"
case "$r" in *"novos=0"*"triados=3"*"por_triar=0 abertos=3"*"mudou=1") ok "triagem sem blocos novos: triados=3, mudou=1";; *) bad "triagem: $r";; esac
tsv p-000001 por-triar p-000002 por-triar > "$T/t3"
r="$(bash "$DELTA" "$T/t3" "$T/t3")"
case "$r" in *"triados=0"*"por_triar=2"*"mudou=0") ok "por-triar que continua por-triar: triados=0";; *) bad "por-triar parado: $r";; esac
# O sentido inverso: um item posto de volta por-triar à mão também é mudança
tsv p-000001 aberto > "$T/g1"; tsv p-000001 por-triar > "$T/g2"
r="$(bash "$DELTA" "$T/g1" "$T/g2")"
case "$r" in *"triados=0 regrediram=1"*"por_triar=1 abertos=0"*"mudou=1") ok "aberto -> por-triar: regrediram=1, mudou=1";; *) bad "regressão: $r";; esac
tsv p-000001 resolvido > "$T/g3"; r="$(bash "$DELTA" "$T/g3" "$T/g2")"
case "$r" in *"regrediram=1"*"mudou=1") ok "resolvido -> por-triar: regrediram=1";; *) bad "regressão de resolvido: $r";; esac
# Novos pelo estado final: um novo que a triagem fecha no mesmo run não é «aberto»
tsv p-000001 aberto > "$T/n0"
for est in caducado resolvido descartado; do
  { tsv p-000001 aberto p-000002 "$est"; } > "$T/n1"
  r="$(bash "$DELTA" "$T/n0" "$T/n1")"
  case "$r" in *"novos=1 novos_abertos=0"*"mudou=1") ok "novo -> $est: novos=1, novos_abertos=0";; *) bad "novo -> $est: $r";; esac
done
{ tsv p-000001 aberto p-000002 caducado; } > "$T/n1"; r="$(bash "$DELTA" "$T/n0" "$T/n1")"
case "$r" in *"caducaram=1"*) ok "novo -> caducado conta em caducaram";; *) bad "novo caducado: $r";; esac
{ tsv p-000001 aberto p-000002 aberto; } > "$T/n1"; r="$(bash "$DELTA" "$T/n0" "$T/n1")"
case "$r" in *"novos=1 novos_abertos=1"*) ok "novo -> aberto: novos_abertos=1";; *) bad "novo aberto: $r";; esac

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

# Resolvido com predicado que volta a dar aberto: reabre, com nota, e a prova antiga fica
PRED="$HERE/../lib/pendentes-predicate.sh"
CW2="$T/proj2"; mkdir -p "$CW2"; : > "$CW2/credenciais.json"
printf 's2\t2026-08-01\tassistant\t%s\n' "$(b64 'Falta apagar o ficheiro credenciais.json')" | bash "$LEDGER" append --cwd "$CW2" >/dev/null
L2="$(bash "$LEDGER" path --cwd "$CW2")"; I2="$(bash "$LEDGER" read --cwd "$CW2" | cut -f1)"
rm "$CW2/credenciais.json"
v="$(bash "$PRED" --meaning open-on-success --project-root "$CW2" -- test -e "$CW2/credenciais.json")"
printf '%s\testado\tresolvido\n%s\tprova\ttest -e saiu 1, open-on-success -> %s\n%s\tpredicado\tmeaning=open-on-success; cmd=test -e %s/credenciais.json\n' "$I2" "$I2" "$v" "$I2" "$CW2" | bash "$LEDGER" merge --cwd "$CW2" >/dev/null
[ "$v" = fechado ] && grep -q '^- predicado: meaning=open-on-success; cmd=test -e ' "$L2" && ok "resolvido grava prova e predicado" || bad "resolvido sem predicado (v=$v)"
bash "$LEDGER" read --cwd "$CW2" > "$T/r1"
: > "$CW2/credenciais.json"
v="$(bash "$PRED" --meaning open-on-success --project-root "$CW2" -- test -e "$CW2/credenciais.json")"
[ "$v" = aberto ] && ok "ficheiro reposto: o predicado dá aberto" || bad "predicado após reposição: $v"
printf '%s\testado\taberto\n' "$I2" | bash "$LEDGER" merge --cwd "$CW2" >/dev/null
bash "$LEDGER" read --cwd "$CW2" > "$T/r2"
grep -q "^- reaberto: $(date +%F)$" "$L2" && grep -q '^- prova-anterior: test -e saiu 1' "$L2" && ! grep -q '^- prova: ' "$L2" && ok "reabriu com '- reaberto: <data>' e a prova antiga movida para prova-anterior" || bad "reabertura sem nota ou prova não movida"
cp "$L2" "$T/pre3"
printf '%s\testado\tresolvido\n' "$I2" | bash "$LEDGER" merge --cwd "$CW2" >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] && cmp -s "$L2" "$T/pre3" && ok "reaberto não volta a resolvido com a prova do facto desmentido" || bad "prova antiga satisfez a guarda (rc=$rc)"
n="$(printf '%s\testado\tresolvido\n%s\tprova\tteste novo, 2.ª medição\n' "$I2" "$I2" | bash "$LEDGER" merge --cwd "$CW2")"
[ "$n" = 1 ] && grep -q '^- prova: teste novo' "$L2" && grep -q '^- prova-anterior: test -e saiu 1' "$L2" && ok "com prova nova volta a resolvido, e o rasto fica" || bad "prova nova (n=$n)"
# descartado reaberto: a razão antiga também não vale
I3="$I2"; printf '%s\testado\taberto\n' "$I3" | bash "$LEDGER" merge --cwd "$CW2" >/dev/null
printf '%s\testado\tdescartado\n%s\trazão\tfora do âmbito\n' "$I3" "$I3" | bash "$LEDGER" merge --cwd "$CW2" >/dev/null
printf '%s\testado\taberto\n' "$I3" | bash "$LEDGER" merge --cwd "$CW2" >/dev/null
printf '%s\testado\tdescartado\n' "$I3" | bash "$LEDGER" merge --cwd "$CW2" >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] && grep -q '^- razão-anterior: fora do âmbito' "$L2" && [ "$(grep -c '^- prova-anterior: ' "$L2")" = 1 ] && grep -q '^- prova-anterior: teste novo' "$L2" && ok "descartado reaberto: razão movida, nova razão exigida" || bad "razão antiga satisfez a guarda (rc=$rc)"
r="$(bash "$DELTA" "$T/r1" "$T/r2")"
case "$r" in *"resolveram=0"*"reabriram=1"*"abertos=1"*"mudou=1") ok "delta conta reabriram=1";; *) bad "delta da reabertura: $r";; esac

# promovido: o mesmo defeito do I1 da fase 3. Um estado que o delta não conhece faz o relatório dizer que nada mudou
tsv p-000001 aberto p-000002 aberto > "$T/pa"
tsv p-000001 promovido p-000002 aberto > "$T/pd"
r="$(bash "$DELTA" "$T/pa" "$T/pd")"
case "$r" in *"novos=0"*"sairam=0"*"resolveram=0"*"reabriram=0 promoveram=1"*"abertos=1"*"promovidos=1 mudou=1") ok "aberto -> promovido: promoveram=1, mudou=1";; *) bad "promoveram: $r";; esac
tsv p-000001 promovido > "$T/pa"; tsv p-000001 promovido > "$T/pd"
r="$(bash "$DELTA" "$T/pa" "$T/pd")"
case "$r" in *"promoveram=0"*"promovidos=1 mudou=0") ok "promovido que continua promovido: promoveram=0, mudou=0";; *) bad "promovido parado: $r";; esac
tsv p-000001 promovido > "$T/pa"; tsv p-000001 aberto > "$T/pd"
r="$(bash "$DELTA" "$T/pa" "$T/pd")"
case "$r" in *"reabriram=1 promoveram=0"*"abertos=1"*"promovidos=0 mudou=1") ok "promovido -> aberto: reabriram=1, mudou=1 (o ledger grava - reaberto:)";; *) bad "promovido reaberto: $r";; esac
tsv p-000009 promovido > "$T/pd"; : > "$T/pa"
r="$(bash "$DELTA" "$T/pa" "$T/pd")"
case "$r" in *"novos=1"*"promoveram=1"*"mudou=1") ok "novo -> promovido conta em promoveram";; *) bad "novo promovido: $r";; esac

[ "$(ls -la "$REAL_HOME/.prumo/pendentes" 2>&1)" = "$REAL_ANTES" ] && ok "ledger real intocado" || bad "ledger real alterado"
echo "$PASS ok, $FAIL falhas"
[ "$FAIL" = 0 ]
