#!/usr/bin/env bash
# Teste de base/lib/pendentes-scan.sh contra uma árvore --projects-root falsa em tmp.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$HERE/../lib/pendentes-scan.sh"
FIX="$HERE/fixtures/pendentes"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
T="$(cd "$T" && pwd -P)"
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); echo "  ok   $1"; }
bad() { FAIL=$((FAIL+1)); echo "  FAIL $1"; }
enc() { printf '%s' "$1" | sed 's/[^A-Za-z0-9]/-/g'; }

mkdir -p "$T/proj/sub/.git" "$T/proj/.git" "$T/proj/node_modules/pkg/.git" "$T/vazio" "$T/root"
P="$(enc "$T/proj")"; S="$(enc "$T/proj/sub")"; A="$(enc "$T")"
mkdir -p "$T/root/$P/archived" "$T/root/$S" "$T/root/$A"
cp "$FIX/s1.jsonl" "$FIX/s2.jsonl" "$T/root/$P/"
cp "$FIX/s3.jsonl" "$T/root/$P/archived/"
cp "$FIX/s4.jsonl" "$T/root/$S/"
cp "$FIX/s5.jsonl" "$T/root/$A/"

run() { bash "$SCRIPT" --projects-root "$T/root" "$@"; }

# Resolução de pastas
got="$(run --cwd "$T/proj" --list-folders 2>/dev/null | sed "s#^$T/root/##" | sort | tr '\n' ' ')"
[ "$got" = "$P $S " ] && ok "resolve proj e sub" || bad "resolve proj e sub: '$got'"
run --cwd "$T/proj" --list-folders 2>/dev/null | grep -q -- "/$A\$" && bad "ancestral entrou" || ok "ancestral não entra"
out="$(run --cwd "$T/vazio" 2>"$T/err")"; rc=$?
[ "$rc" = 0 ] && [ -z "$out" ] && [ -s "$T/err" ] && ok "sem pasta: exit 0, stdout vazio, stderr com nota" || bad "sem pasta (rc=$rc)"

# Extracção
out="$(run --cwd "$T/proj" 2>/dev/null)"
printf '%s\n' "$out" | grep -q '^s2'"$(printf '\t')" && bad "s2 (1 mensagem) contribuiu" || ok "s2 descartada"
printf '%s\n' "$out" | grep -q '^{"type":' && bad "linha JSON crua na saída" || ok "sem JSON cru"
n1="$(printf '%s\n' "$out" | grep -c '^s1'"$(printf '\t')")"
[ "$n1" = 4 ] && ok "s1 com 4 linhas" || bad "s1 linhas=$n1"
printf '%s\n' "$out" | grep -q '^s3'"$(printf '\t')" && ok "s3 (archived) identificada como s3" || bad "s3 em falta"
out2="$(run --cwd "$T/proj" --exclude-session s1 2>/dev/null)"
printf '%s\n' "$out2" | grep -q '^s1'"$(printf '\t')" && bad "s1 não excluída" || ok "--exclude-session remove s1"
printf '%s\n' "$out2" | grep -q '^s3'"$(printf '\t')" && printf '%s\n' "$out2" | grep -q '^s4'"$(printf '\t')" && ok "s3 e s4 mantidas" || bad "s3/s4 perdidas"
printf '%s\n' "$out" | grep -q '^s5' && bad "s5 ancestral extraída" || ok "s5 fora"

# Robustez
BASH_BIN="$(command -v bash)"; TO="$(command -v timeout || command -v gtimeout || true)"
for a in --cwd --exclude-session --projects-root; do
  if [ -n "$TO" ]; then "$TO" 5 "$BASH_BIN" "$SCRIPT" $a >/dev/null 2>"$T/err"; rc=$?
  else "$BASH_BIN" "$SCRIPT" $a >/dev/null 2>"$T/err" & pid=$!; sleep 2; kill $pid 2>/dev/null && rc=124 || { wait $pid; rc=$?; }; fi
  [ "$rc" = 2 ] && [ -s "$T/err" ] && ok "$a sem valor sai 2 sem pendurar" || bad "$a sem valor (rc=$rc)"
done
PATH=/nonexistent "$BASH_BIN" "$SCRIPT" --cwd "$T/proj" --projects-root "$T/root" >"$T/o" 2>"$T/err"; rc=$?
[ "$rc" != 0 ] && [ -s "$T/err" ] && [ ! -s "$T/o" ] && ok "sem jq: exit $rc e nota em stderr" || bad "sem jq (rc=$rc)"
cp "$FIX/s6.jsonl" "$T/root/$S/"
out="$(run --cwd "$T/proj" 2>/dev/null | grep -c "^s6$(printf '\t')")"
[ "$out" = 3 ] && ok "s6: mensagens válidas todas extraídas apesar de elementos malformados" || bad "s6 linhas=$out (esperado 3)"
cp "$FIX/s4.jsonl" "$T/root/$S/ilegivel.jsonl"; chmod 000 "$T/root/$S/ilegivel.jsonl"
out="$(run --cwd "$T/proj" 2>"$T/err")"
grep -q 'ilegivel' "$T/err" && ok "ficheiro recusado pelo jq nomeado em stderr" || bad "sem nota para ilegivel"
printf '%s\n' "$out" | grep -q "^s1$(printf '\t')" && ok "scan continua nos outros ficheiros" || bad "scan parou"
chmod 644 "$T/root/$S/ilegivel.jsonl"

echo "$PASS ok, $FAIL falhas"
[ "$FAIL" = 0 ]
