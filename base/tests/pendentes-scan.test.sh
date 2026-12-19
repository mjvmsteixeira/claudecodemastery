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

# Os fixtures acabam de ser criados (mtime = agora): os testes gerais incluem a sessão viva; a exclusão tem testes próprios.
run() { bash "$SCRIPT" --projects-root "$T/root" --incluir-sessao-viva "$@"; }

# Resolução de pastas
got="$(run --cwd "$T/proj" --list-folders 2>/dev/null | sed "s#^$T/root/##" | sort | tr '\n' ' ')"
[ "$got" = "$P $S " ] && ok "resolve proj e sub" || bad "resolve proj e sub: '$got'"
lf="$(run --cwd "$T/proj" --list-folders 2>/dev/null)"
[ -n "$lf" ] && ! printf '%s\n' "$lf" | grep -q -- "/$A\$" && ok "ancestral não entra (lista não vazia)" || bad "ancestral entrou ou lista vazia"
out="$(run --cwd "$T/vazio" 2>"$T/err")"; rc=$?
[ "$rc" = 0 ] && [ -z "$out" ] && [ -s "$T/err" ] && ok "sem pasta: exit 0, stdout vazio, stderr com nota" || bad "sem pasta (rc=$rc)"

# Extracção
out="$(run --cwd "$T/proj" --mensagens 2>/dev/null)"
printf '%s\n' "$out" | grep -q '^s1'"$(printf '\t')" && ! printf '%s\n' "$out" | grep -q '^s2'"$(printf '\t')" && ok "s2 descartada (e s1 presente: a saída não está vazia)" || bad "s2 (1 mensagem) contribuiu ou a saída está vazia"
printf '%s\n' "$out" | grep -q '^{"type":' && bad "linha JSON crua na saída" || ok "sem JSON cru"
n1="$(printf '%s\n' "$out" | grep -c '^s1'"$(printf '\t')")"
[ "$n1" = 4 ] && ok "s1 com 4 linhas" || bad "s1 linhas=$n1"
printf '%s\n' "$out" | grep -q '^s3'"$(printf '\t')" && ok "s3 (archived) identificada como s3" || bad "s3 em falta"
out2="$(run --cwd "$T/proj" --mensagens --exclude-session s1 2>/dev/null)"
printf '%s\n' "$out2" | grep -q '^s1'"$(printf '\t')" && bad "s1 não excluída" || ok "--exclude-session remove s1"
printf '%s\n' "$out2" | grep -q '^s3'"$(printf '\t')" && printf '%s\n' "$out2" | grep -q '^s4'"$(printf '\t')" && ok "s3 e s4 mantidas" || bad "s3/s4 perdidas"
[ -n "$out" ] && ! printf '%s\n' "$out" | grep -q '^s5' && ok "s5 fora (saída não vazia)" || bad "s5 ancestral extraída ou saída vazia"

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
out="$(run --cwd "$T/proj" --mensagens 2>/dev/null | grep -c "^s6$(printf '\t')")"
[ "$out" = 3 ] && ok "s6: mensagens válidas todas extraídas apesar de elementos malformados" || bad "s6 linhas=$out (esperado 3)"
cp "$FIX/s4.jsonl" "$T/root/$S/ilegivel.jsonl"; chmod 000 "$T/root/$S/ilegivel.jsonl"
out="$(run --cwd "$T/proj" --mensagens 2>"$T/err")"
grep -q 'ilegivel' "$T/err" && ok "ficheiro recusado pelo jq nomeado em stderr" || bad "sem nota para ilegivel"
printf '%s\n' "$out" | grep -q "^s1$(printf '\t')" && ok "scan continua nos outros ficheiros" || bad "scan parou"
chmod 644 "$T/root/$S/ilegivel.jsonl"

# Detecção e dedupe
b64d() { base64 -d 2>/dev/null || base64 -D; }
TAB="$(printf '\t')"
CORPUS="$HERE/fixtures/pendentes-corpus.txt"
mkdir -p "$T/fx" "$T/root2/$(enc "$T/det")" "$T/det"
parse_fixture() {
  awk -v d="$2" '/^===== \[/ { if ($0 !~ / · (PENDENCIA|NEGATIVO)$/) { print "cabeçalho sem marca: " $0 > "/dev/stderr"; bad=1; exit }
      n++; f=sprintf("%s/%03d", d, n); hdr=$0; sub(/^===== \[/,"",hdr);
      print substr(hdr,1,10) > (f ".data"); split(hdr, a, " "); print a[2] > (f ".papel");
      print (hdr ~ / · PENDENCIA$/ ? "PENDENCIA" : "NEGATIVO") > (f ".marca"); next }
    n > 0 { print > (f ".txt") }
    END { exit bad }' "$1"
}
parse_fixture "$CORPUS" "$T/fx" 2>"$T/perr" && ok "fixture: todos os cabeçalhos têm marca" || bad "fixture: $(cat "$T/perr")"
mkdir -p "$T/fxbad"; printf '===== [2025-01-01] assistant\ncorpo\n' > "$T/fxbad.txt"
parse_fixture "$T/fxbad.txt" "$T/fxbad" 2>"$T/perr"; rc=$?
[ "$rc" != 0 ] && grep -q 'sem marca' "$T/perr" && ok "parser recusa cabeçalho sem marca" || bad "parser aceitou cabeçalho sem marca (rc=$rc)"
DET="$T/root2/$(enc "$T/det")"
nb="$(ls "$T/fx"/*.marca | wc -l | tr -d ' ')"
for m in "$T"/fx/*.marca; do
  b="${m%.marca}"; id="f$(basename "$b")"
  { jq -nc --rawfile t "$b.txt" --arg r "$(cat "$b.papel")" --arg ts "$(cat "$b.data")T10:00:00.000Z" '{type:$r,timestamp:$ts,message:{content:$t}}'
    jq -nc --arg ts "$(cat "$b.data")T10:01:00.000Z" '{type:"user",timestamp:$ts,message:{content:"ok"}}'; } > "$DET/$id.jsonl"
done
run2() { bash "$SCRIPT" --projects-root "$T/root2" --incluir-sessao-viva --cwd "$T/det" "$@"; }
saida="$(run2 2>/dev/null)"
caught=0; falsos=0; falta=""
for m in "$T"/fx/*.marca; do
  b="${m%.marca}"; id="f$(basename "$b")"
  if printf '%s\n' "$saida" | grep -q "^$id$TAB"; then
    [ "$(cat "$m")" = PENDENCIA ] && caught=$((caught+1)) || falsos=$((falsos+1))
  else
    [ "$(cat "$m")" = PENDENCIA ] && falta="$falta $id"
  fi
done
total_p="$(grep -l '^PENDENCIA$' "$T"/fx/*.marca | wc -l | tr -d ' ')"
[ "$nb" = 26 ] && [ "$total_p" = 20 ] && ok "fixture lido: 26 blocos, 20 PENDENCIA (preâmbulo ignorado)" || bad "fixture: nb=$nb pend=$total_p"
[ "$caught" = "$total_p" ] && ok "fixture: apanha os $total_p blocos de pendência" || bad "fixture: apanhou $caught de $total_p; em falta:$falta"
[ "$falsos" = 0 ] && ok "fixture: nenhum dos NEGATIVO" || bad "fixture: $falsos NEGATIVO apanhados"

# Pendência a mais de 12 linhas de um cabeçalho "o que ficou feito": o bloco tem de conter a pendência
printf '%s\n' "$saida" | grep "^f026$TAB" | cut -f4 | b64d | grep -q 'acessos-temp' && ok "fixture: pendência além da janela do 'ficou feito' é apanhada" || bad "fixture: f026 perdeu a pendência real (bloco abriu no 'ficou feito')"

# 4 campos, 4.º descodifica, data só AAAA-MM-DD
mau=0
while IFS= read -r l; do
  [ -n "$l" ] || continue
  [ "$(printf '%s' "$l" | awk -F'\t' '{print NF}')" = 4 ] || mau=1
  printf '%s' "$l" | cut -f2 | grep -Eq '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' || mau=1
  printf '%s' "$l" | cut -f3 | grep -Eq '^(user|assistant)$' || mau=1
  printf '%s' "$l" | cut -f4 | b64d | grep -q . || mau=1
done <<EOF
$saida
EOF
[ "$mau" = 0 ] && [ -n "$saida" ] && ok "cada linha: 4 campos, data ISO, papel, base64 válido" || bad "formato de saída inválido"

# Neutralização
run3() { bash "$SCRIPT" --projects-root "$T/root3" --incluir-sessao-viva --cwd "$T/neu" "$@"; }
mkdir -p "$T/neu" "$T/root3/$(enc "$T/neu")"
jq -nc '{type:"assistant",timestamp:"2025-04-01T10:00:00Z",message:{content:"Fica em aberto: \u001b[31mvermelho\b\u2028segunda linha\r\nterceira linha"}}' > "$T/root3/$(enc "$T/neu")/n1.jsonl"
jq -nc '{type:"user",timestamp:"2025-04-01T10:01:00Z",message:{content:"ok"}}' >> "$T/root3/$(enc "$T/neu")/n1.jsonl"
blk="$(run3 2>/dev/null | cut -f4 | b64d)"
[ -n "$blk" ] && ! printf '%s' "$blk" | grep -q "$(printf '\033')" && ok "ESC retirado (bloco não vazio)" || bad "ESC sobreviveu ou bloco vazio"
[ -n "$blk" ] && ! printf '%s' "$blk" | grep -q "$(printf '\010')" && ok "backspace retirado (bloco não vazio)" || bad "backspace sobreviveu ou bloco vazio"
printf '%s' "$blk" | grep -q 'segunda linha' && printf '%s' "$blk" | grep -q '⏎ segunda linha ⏎ terceira linha' && ok "U+2028 e CRLF viram ⏎" || bad "quebras: '$blk'"

jq -nc '{type:"assistant",timestamp:"2025-04-01T10:00:00Z",message:{content:"Fica em aberto: a\tb"}}' > "$T/root3/$(enc "$T/neu")/t1.jsonl"
jq -nc '{type:"user",timestamp:"2025-04-01T10:01:00Z",message:{content:"ok"}}' >> "$T/root3/$(enc "$T/neu")/t1.jsonl"
run3 2>/dev/null | grep "^t1$TAB" | cut -f4 | b64d | grep -q 'a b' && ok "tabulação vira espaço" || bad "tabulação não virou espaço"

# Dedupe: mesmo início, duas mensagens, uma linha
for i in 1 2; do
  jq -nc --arg t "Fica em aberto a decisão sobre a cache partilhada, que depende do orçamento e do calendário da equipa de integração, que ainda não fechou a lista dos clientes que precisam do formato antigo nem confirmou a janela de manutenção do próximo trimestre. Variante $i" '{type:"assistant",timestamp:"2025-04-0'$i'T10:00:00Z",message:{content:$t}}'
done > "$T/root3/$(enc "$T/neu")/d1.jsonl"
jq -nc '{type:"user",timestamp:"2025-04-03T10:01:00Z",message:{content:"ok"}}' >> "$T/root3/$(enc "$T/neu")/d1.jsonl"
n="$(run3 2>/dev/null | grep -c "^d1$TAB")"
[ "$n" = 1 ] && ok "mesmo início dá uma linha" || bad "dedupe: $n linhas"
ex="$(run3 --exclude-session d1 2>/dev/null)"
[ "$(printf '%s\n' "$ex" | grep -c "^d1$TAB")" = 0 ] && [ "$(printf '%s\n' "$ex" | grep -c "^n1$TAB")" = 1 ] && ok "--exclude-session também no modo blocos" || bad "exclude no modo blocos"

# Ruído de harness não produz bloco
jq -nc '{type:"user",timestamp:"2025-04-05T10:00:00Z",message:{content:"This session is being continued from a previous conversation. O que falta: tudo."}}' > "$T/root3/$(enc "$T/neu")/r1.jsonl"
jq -nc '{type:"user",timestamp:"2025-04-05T10:01:00Z",message:{content:"<system-reminder>Fica em aberto isto.</system-reminder>\n<task-notification>em aberto</task-notification> olá"}}' >> "$T/root3/$(enc "$T/neu")/r1.jsonl"
saida3="$(run3 2>/dev/null)"
[ "$(printf '%s\n' "$saida3" | grep -c "^n1$TAB")" = 1 ] && [ "$(printf '%s\n' "$saida3" | grep -c "^r1$TAB")" = 0 ] && ok "ruído de harness ignorado (n1 do mesmo scan está presente)" || bad "ruído gerou bloco ou o scan não produziu nada"

# bloco_chave: uma só função, partilhada por source
( . "$SCRIPT"; k="$(printf '%s' 'Olá, Mundo! 123 ⏎ x' | bloco_chave)"
  e="$(printf '%s' 'OláMundo123x' | shasum -a 256 | cut -d' ' -f1)"
  [ "$k" = "$e" ] ) && ok "bloco_chave = sha256 dos alfanuméricos (source só define funções)" || bad "bloco_chave"
( . "$SCRIPT"; a="$(printf '%s' "$(printf 'a%.0s' $(seq 1 250))" | bloco_chave)"; b="$(printf '%s' "$(printf 'a%.0s' $(seq 1 200))zzz" | bloco_chave)"; [ "$a" = "$b" ] ) && ok "bloco_chave usa só 200 caracteres" || bad "bloco_chave 200"

# Sessão viva: excluída por defeito (mtime < 120 s), incluída com a flag, e as antigas não são afectadas
mkdir -p "$T/viva" "$T/root4/$(enc "$T/viva")"
V="$T/root4/$(enc "$T/viva")"
for id in nova velha; do
  jq -nc --arg id "$id" '{type:"assistant",timestamp:"2025-05-01T10:00:00Z",message:{content:"Fica em aberto: decidir o destino dos backups da sessão \($id)"}}' > "$V/$id.jsonl"
  jq -nc '{type:"user",timestamp:"2025-05-01T10:01:00Z",message:{content:"ok"}}' >> "$V/$id.jsonl"
done
touch -t 202001010000 "$V/velha.jsonl"
run4() { bash "$SCRIPT" --projects-root "$T/root4" --cwd "$T/viva" "$@"; }
d="$(run4 2>"$T/err")"
printf '%s\n' "$d" | grep -q "^velha$TAB" && ! printf '%s\n' "$d" | grep -q "^nova$TAB" && ok "sessão modificada há segundos excluída por defeito; a antiga fica" || bad "exclusão por mtime: '$(printf '%s' "$d" | cut -f1 | tr '\n' ' ')'"
grep -q 'nova' "$T/err" && ok "a exclusão da sessão viva é dita em stderr" || bad "exclusão silenciosa"
d="$(run4 --incluir-sessao-viva 2>/dev/null)"
printf '%s\n' "$d" | grep -q "^nova$TAB" && printf '%s\n' "$d" | grep -q "^velha$TAB" && ok "--incluir-sessao-viva desliga a exclusão" || bad "--incluir-sessao-viva"
touch -t 202001010000 "$V/nova.jsonl"
d="$(run4 2>/dev/null)"
printf '%s\n' "$d" | grep -q "^nova$TAB" && ok "a mesma sessão, já parada há mais de 2 min, deixa de ser excluída" || bad "sessão antiga excluída"
touch "$V/velha.jsonl"
d="$(run4 --exclude-session nova 2>/dev/null)"
[ -z "$d" ] && ok "--exclude-session e mtime combinam-se (nova por id, velha por mtime)" || bad "combinação de exclusões"

echo "$PASS ok, $FAIL falhas"
[ "$FAIL" = 0 ]
