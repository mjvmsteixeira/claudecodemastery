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

# ---- Varredura incremental (--state / --state-out)
LEDGER_SH="$HERE/../lib/pendentes-ledger.sh"
HOME_INC="$T/home-inc"; mkdir -p "$HOME_INC"
L() { HOME="$HOME_INC" bash "$LEDGER_SH" "$@"; }
INC="$T/inc"; mkdir -p "$INC"; RI="$T/rootinc/$(enc "$INC")"; mkdir -p "$RI/archived"
mkmsg() { jq -nc --arg r "$2" --arg t "$3" --arg ts "$4" '{type:$r,timestamp:$ts,message:{content:$t}}' >> "$1"; }
mkmsg "$RI/ia.jsonl" assistant "Fica em aberto: decidir o backup da base A" 2026-01-01T10:00:00Z
mkmsg "$RI/ia.jsonl" user "ok" 2026-01-01T10:01:00Z
mkmsg "$RI/ib.jsonl" assistant "Fica em aberto: decidir o backup da base B" 2026-01-02T10:00:00Z
mkmsg "$RI/ib.jsonl" user "ok" 2026-01-02T10:01:00Z
mkmsg "$RI/ic.jsonl" assistant "Fica em aberto: decidir o backup da base C" 2026-01-03T10:00:00Z
mkmsg "$RI/ic.jsonl" user "ok" 2026-01-03T10:01:00Z
runi() { bash "$SCRIPT" --projects-root "$T/rootinc" --incluir-sessao-viva --cwd "$INC" "$@"; }
# uma corrida completa como a da skill: scan -> append -> (só se tudo correu bem) state --write
ciclo() {
  L state --cwd "$INC" > "$T/st.in" 2>/dev/null
  runi --state "$T/st.in" --state-out "$T/st.out" > "$T/ciclo.tsv" 2>"$T/ciclo.err"
  L append --cwd "$INC" < "$T/ciclo.tsv" > "$T/ciclo.n" 2>>"$T/ciclo.err" && L state --cwd "$INC" --write < "$T/st.out"
}
nl() { if [ -s "$1" ]; then wc -l < "$1" | tr -d ' '; else echo 0; fi; }
blocos_de() { cut -f1 "$1" | grep -c "^$2\$"; }

# R2: sem bloco de estado = «nunca varri». O ledger existe e tem itens (como o de uma instalação anterior a esta fase).
runi > "$T/inc0.tsv" 2>/dev/null; L append --cwd "$INC" < "$T/inc0.tsv" >/dev/null
[ -z "$(L state --cwd "$INC")" ] && ok "ledger com itens e sem bloco de estado: state vazio" || bad "state de ledger antigo não está vazio"
L state --cwd "$INC" > "$T/st.in"
runi --state "$T/st.in" > "$T/inc1.tsv" 2>/dev/null
[ "$(nl "$T/inc1.tsv")" = 3 ] && cmp -s "$T/inc0.tsv" "$T/inc1.tsv" && ok "R2: estado ausente processa tudo (3 blocos, igual a sem --state)" || bad "R2: estado ausente saltou sessões ($(nl "$T/inc1.tsv") linhas)"
runi --state "$T/nao-existe" > "$T/inc1b.tsv" 2>"$T/err"
[ "$(nl "$T/inc1b.tsv")" = 3 ] && grep -q 'ilegível' "$T/err" && ok "R2: --state para ficheiro inexistente: varredura completa e aviso" || bad "R2: --state inexistente"

# 1) a primeira corrida regista; a segunda não tem nada de novo
ciclo
[ "$(L state --cwd "$INC" | wc -l | tr -d ' ')" = 3 ] && ok "primeira corrida: 3 sessões no estado" || bad "estado após a primeira corrida: $(L state --cwd "$INC" | wc -l)"
ciclo
[ "$(nl "$T/ciclo.tsv")" = 0 ] && [ "$(cat "$T/ciclo.n")" = 0 ] && ok "segunda corrida sem novidade: zero linhas" || bad "segunda corrida: $(nl "$T/ciclo.tsv") linhas"

# 2) duas mensagens novas numa sessão: sai só o que é novo
mkmsg "$RI/ia.jsonl" assistant "Falta decidir o prazo da migração Z" 2026-01-04T10:00:00Z
mkmsg "$RI/ia.jsonl" assistant "Falta confirmar as permissões do utilizador Y" 2026-01-04T10:05:00Z
ciclo
[ "$(nl "$T/ciclo.tsv")" = 2 ] && [ "$(blocos_de "$T/ciclo.tsv" ia)" = 2 ] && ok "duas mensagens novas: saem exactamente 2 blocos, só da sessão que cresceu" || bad "incremental: $(nl "$T/ciclo.tsv") linhas"
[ "$(cat "$T/ciclo.n")" = 2 ] && ok "o append regista os 2 itens novos" || bad "append registou $(cat "$T/ciclo.n")"
ciclo; [ "$(nl "$T/ciclo.tsv")" = 0 ] && ok "e a corrida seguinte volta a zero" || bad "voltou a haver linhas"

# 3) uma sessão desaparece da pasta: o estado não perde as outras entradas
antes="$(L state --cwd "$INC" | cut -f1 | sort | tr '\n' ' ')"
rm "$RI/ib.jsonl"
ciclo
depois="$(L state --cwd "$INC" | cut -f1 | sort | tr '\n' ' ')"
[ "$antes" = "ia ib ic " ] && [ "$depois" = "$antes" ] && ok "sessão desaparecida: o estado mantém as 3 entradas" || bad "estado '$antes' -> '$depois'"
[ "$(nl "$T/ciclo.tsv")" = 0 ] && ok "sessão desaparecida: nada reprocessado" || bad "reprocessou ao desaparecer"

# 4) arquivada com o mesmo nome é a mesma sessão
mv "$RI/ic.jsonl" "$RI/archived/ic.jsonl"
ciclo
[ "$(nl "$T/ciclo.tsv")" = 0 ] && [ "$(L state --cwd "$INC" | grep -c "^ic$TAB")" = 1 ] && ok "sessão movida para archived/: a mesma, sem reprocessar nem duplicar a entrada" || bad "archived tratada como nova"

# 5) R1: o discriminante. Cada adulteração tem de fazer reprocessar a sessão inteira (ia: 3 blocos).
st_ia() { L state --cwd "$INC" | grep "^ia$TAB"; }
tentar() { # $1 = descrição, $2 = nova linha de estado para ia (vazio = sem entrada)
  L state --cwd "$INC" | grep -v "^ia$TAB" > "$T/st.mod"; [ -z "$2" ] || printf '%s\n' "$2" >> "$T/st.mod"
  runi --state "$T/st.mod" > "$T/r1.tsv" 2>/dev/null
  [ "$(blocos_de "$T/r1.tsv" ia)" = 3 ] && ok "R1: $1 -> sessão reprocessada inteira" || bad "R1: $1 -> saíram $(blocos_de "$T/r1.tsv" ia) blocos de ia (esperado 3)"
}
IFS="$TAB" read -r _ N0 B0 H0 F0 <<STIA
$(st_ia)
STIA
st_ia > "$T/st.ctl"; runi --state "$T/st.ctl" > "$T/r0.tsv" 2>/dev/null
[ "$(blocos_de "$T/r0.tsv" ia)" = 0 ] && ok "R1 (controlo): com o estado intacto a sessão é saltada" || bad "R1 controlo"
tentar "hash do prefixo diferente" "$(printf 'ia\t%s\t%s\t%s\t%s' "$N0" "$B0" "$(printf 'a%.0s' $(seq 1 64))" "$F0")"
tentar "impressão do filtro diferente (jq/extracção/padrões mudaram)" "$(printf 'ia\t%s\t%s\t%s\t%s' "$N0" "$B0" "$H0" "0000000000000000")"
tentar "ficheiro mais pequeno do que o registado" "$(printf 'ia\t%s\t%s\t%s\t%s' "$N0" "$((B0 + 1000))" "$H0" "$F0")"
tentar "linha de estado truncada" "$(printf 'ia\t%s\t%s' "$N0" "$B0")"
tentar "contagem não numérica" "$(printf 'ia\tx\t%s\t%s\t%s' "$B0" "$H0" "$F0")"
tentar "bytes a zero" "$(printf 'ia\t%s\t0\t%s\t%s' "$N0" "$H0" "$F0")"
tentar "entrada duplicada para a mesma sessão" "$(printf 'ia\t%s\t%s\t%s\t%s\nia\t%s\t%s\t%s\t%s' "$N0" "$B0" "$H0" "$F0" "$N0" "$B0" "$H0" "$F0")"
tentar "sem entrada para a sessão" ""
# reescrita do ficheiro com o MESMO tamanho: só o hash a apanha
cp "$RI/ia.jsonl" "$T/ia.bak"
python3 -I - "$RI/ia.jsonl" <<'PY'
import sys
p = sys.argv[1]; d = open(p, "rb").read(); open(p, "wb").write(d.replace(b"base A", b"base Q", 1))
PY
[ "$(wc -c < "$RI/ia.jsonl")" = "$(wc -c < "$T/ia.bak")" ] && ! cmp -s "$RI/ia.jsonl" "$T/ia.bak" || bad "fixture de reescrita inválido"
L state --cwd "$INC" > "$T/st.rw"; runi --state "$T/st.rw" > "$T/r2.tsv" 2>/dev/null
[ "$(blocos_de "$T/r2.tsv" ia)" = 3 ] && ok "R1: reescrita com o mesmo tamanho -> reprocessada (o tamanho sozinho não chegava)" || bad "R1: reescrita com o mesmo tamanho passou despercebida"
cp "$T/ia.bak" "$RI/ia.jsonl"
# o filtro de verdade: um jq editado, ou um deteccao.md editado, também invalida o estado
for alvo in jq padroes; do
  P2="$T/plug-$alvo"; mkdir -p "$P2/lib" "$P2/skills/prumo-pendentes/references"
  cp "$SCRIPT" "$P2/lib/"; cp "$HERE/../skills/prumo-pendentes/references/deteccao.md" "$P2/skills/prumo-pendentes/references/"
  if [ "$alvo" = jq ]; then sed -i.bak 's/select((.txt|length) > 0)/select((.txt|length) > 0)\n  /' "$P2/lib/pendentes-scan.sh"
  else printf '\n# comentário novo\n' >> "$P2/skills/prumo-pendentes/references/deteccao.md"; fi
  cmp -s "$SCRIPT" "$P2/lib/pendentes-scan.sh" && [ "$alvo" = jq ] && bad "fixture do filtro $alvo não mudou"
  L state --cwd "$INC" > "$T/st.f"
  bash "$P2/lib/pendentes-scan.sh" --projects-root "$T/rootinc" --incluir-sessao-viva --cwd "$INC" --state "$T/st.f" > "$T/rf.tsv" 2>/dev/null
  [ "$(blocos_de "$T/rf.tsv" ia)" = 3 ] && ok "R1: $alvo alterado na versão nova do plugin -> estado antigo ignorado, sessão reprocessada" || bad "R1: $alvo alterado e o estado antigo foi aceite ($(nl "$T/rf.tsv") linhas)"
done
# um estado partido ou duplicado no ledger também falha fechado
LED="$(L path --cwd "$INC")"; cp "$LED" "$T/led.bom"
printf '<!-- estado-varredura\nia\t1\t1\tab\tcd\n-->\n' >> "$LED"
L state --cwd "$INC" > "$T/o" 2>"$T/err"; [ ! -s "$T/o" ] && grep -q 'partido ou duplicado' "$T/err" && ok "R1: dois blocos de estado -> state vazio e aviso" || bad "dois blocos"
cp "$T/led.bom" "$LED"; printf '<!-- estado-varredura\nia\t1\t1\tab\tcd\n' >> "$LED"
L state --cwd "$INC" > "$T/o" 2>/dev/null; [ ! -s "$T/o" ] && ok "R1: bloco sem fecho -> state vazio" || bad "bloco sem fecho"
cp "$T/led.bom" "$LED"

# 6) crescimento: só o que é novo, outra vez
mkmsg "$RI/ia.jsonl" user "Em aberto: confirmar o contrato W" 2026-01-05T10:00:00Z
ciclo
[ "$(nl "$T/ciclo.tsv")" = 1 ] && ok "nova camada de mensagens: só 1 bloco novo" || bad "nova camada: $(nl "$T/ciclo.tsv")"

# 7) última linha sem \n: emitida, mas não contada; completada depois não se perde nem duplica
printf '%s' "$(jq -nc '{type:"assistant",timestamp:"2026-01-06T10:00:00Z",message:{content:"Fica em aberto: renovar o certificado V"}}')" >> "$RI/ia.jsonl"
ciclo
[ "$(nl "$T/ciclo.tsv")" = 1 ] && [ "$(cat "$T/ciclo.n")" = 1 ] && ok "linha final sem newline é emitida e registada na corrida em que aparece" || bad "linha parcial: $(nl "$T/ciclo.tsv") / $(cat "$T/ciclo.n")"
printf '\n' >> "$RI/ia.jsonl"
mkmsg "$RI/ia.jsonl" user "ok, anotado" 2026-01-06T10:02:00Z
ciclo
[ "$(cat "$T/ciclo.n")" = 0 ] && ok "linha parcial depois completada: o append não duplica (o ledger é idempotente)" || bad "duplicou: $(cat "$T/ciclo.n")"
ciclo; [ "$(nl "$T/ciclo.tsv")" = 0 ] && ok "e depois estabiliza em zero" || bad "não estabilizou"

# 8) sessões que não podem ser registadas: 1 mensagem, viva, excluída, id repetido
mkmsg "$RI/id.jsonl" assistant "Fica em aberto: decidir a rede D" 2026-01-07T10:00:00Z
ciclo
! L state --cwd "$INC" | grep -q "^id$TAB" && [ "$(nl "$T/ciclo.tsv")" = 0 ] && ok "sessão de 1 mensagem: descartada e não registada" || bad "sessão de 1 mensagem registada"
mkmsg "$RI/id.jsonl" user "ok" 2026-01-07T10:01:00Z
ciclo
[ "$(nl "$T/ciclo.tsv")" = 1 ] && L state --cwd "$INC" | grep -q "^id$TAB" && ok "a mesma sessão, ao chegar a 2 mensagens, é processada desde o princípio" || bad "sessão que chegou a 2 mensagens"
mkmsg "$RI/ie.jsonl" assistant "Fica em aberto: decidir a rede E" 2026-01-08T10:00:00Z; mkmsg "$RI/ie.jsonl" user "ok" 2026-01-08T10:01:00Z
bash "$SCRIPT" --projects-root "$T/rootinc" --cwd "$INC" --state-out "$T/so" >/dev/null 2>&1
! grep -q "^ie$TAB" "$T/so" && ok "sessão viva: não entra no estado" || bad "sessão viva registada"
runi --exclude-session ie --state-out "$T/so" >/dev/null 2>&1
! grep -q "^ie$TAB" "$T/so" && ok "sessão excluída por id: não entra no estado" || bad "sessão excluída registada"
cp "$RI/ie.jsonl" "$RI/archived/ie.jsonl"
runi --state-out "$T/so" >/dev/null 2>&1
! grep -q "^ie$TAB" "$T/so" && ok "id em dois ficheiros: não entra no estado" || bad "id repetido registado"
rm "$RI/ie.jsonl" "$RI/archived/ie.jsonl"

# 9) o --state-out nunca fica com conteúdo de uma corrida anterior
printf 'x\n' > "$T/so"; bash "$SCRIPT" --cwd "$T/vazio" --projects-root "$T/root" --state-out "$T/so" >/dev/null 2>&1
[ ! -s "$T/so" ] && ok "sem pastas: --state-out é esvaziado" || bad "--state-out ficou com conteúdo velho"
bash "$SCRIPT" --cwd "$INC" --projects-root "$T/rootinc" --state-out "$T/nao/existe/so" >/dev/null 2>&1; [ $? = 2 ] && ok "--state-out não escrevível: exit 2" || bad "--state-out inválido"

# extracção Python que rebenta: exit 3, nada de estado, nada de saída tranquila
P3="$T/plug-py"; mkdir -p "$P3/lib" "$P3/skills/prumo-pendentes/references"
cp "$SCRIPT" "$P3/lib/"; cp "$HERE/../skills/prumo-pendentes/references/deteccao.md" "$P3/skills/prumo-pendentes/references/"
printf '```padroes\n(\n```\n' >> "$P3/skills/prumo-pendentes/references/deteccao.md"
printf 'velho\n' > "$T/so"
bash "$P3/lib/pendentes-scan.sh" --projects-root "$T/rootinc" --incluir-sessao-viva --cwd "$INC" --state-out "$T/so" >"$T/o3" 2>"$T/e3"; rc=$?
[ "$rc" = 3 ] && [ ! -s "$T/so" ] && grep -q 'não aconteceu' "$T/e3" && ok "extracção Python rebenta: exit 3, nota em stderr, --state-out vazio" || bad "extracção rebentada: rc=$rc"

# jq que falha a meio: a sessão NÃO pode entrar no estado (senão a corrida seguinte dá «nada de novo» sem o ser)
REALJQ="$(command -v jq)"; FB="$T/fakebin"; mkdir -p "$FB"
cat > "$FB/jq" <<FAKE
#!/bin/bash
# FAKE_FAIL_CALL=N: na chamada N emite só as 2 primeiras linhas (se FAKE_EMIT=1) e sai 5; as outras são o jq verdadeiro
n=\$(cat "$T/jqn" 2>/dev/null || echo 0); n=\$((n+1)); echo \$n > "$T/jqn"
if [ "\$n" = "\${FAKE_FAIL_CALL:-0}" ]; then
  if [ "\${FAKE_EMIT:-0}" = 1 ]; then "$REALJQ" "\$@" | head -2; fi
  exit 5
fi
exec "$REALJQ" "\$@"
FAKE
chmod +x "$FB/jq"
JQD="$T/jqf"; mkdir -p "$JQD"; RJ="$T/rootjq/$(enc "$JQD")"; mkdir -p "$RJ"
fakescan() { echo 0 > "$T/jqn"; PATH="$FB:$PATH" FAKE_FAIL_CALL="$1" FAKE_EMIT="$2" bash "$SCRIPT" --projects-root "$T/rootjq" --incluir-sessao-viva --cwd "$JQD" --state-out "$T/jq.so" >"$T/jq.out" 2>/dev/null; }
for i in 1 2 3 4; do mkmsg "$RJ/ja.jsonl" assistant "Fica em aberto: decidir o ponto $i" 2026-02-0${i}T10:00:00Z; done
fakescan 1 1
[ -s "$T/jq.out" ] && ! grep -q "^ja$TAB" "$T/jq.so" && ok "jq que corta a saída e sai 5 (corrida completa): a sessão não entra no estado" || bad "jq a meio: sessão registada no estado (rc1)"
fakescan 0 0
grep -q "^ja$TAB" "$T/jq.so" && ok "controlo: sem falha do jq, a mesma sessão entra no estado" || bad "controlo: sessão não registada"
printf '%s' "$(jq -nc '{type:"assistant",timestamp:"2026-02-09T10:00:00Z",message:{content:"Fica em aberto: ponto parcial"}}')" >> "$RJ/ja.jsonl"
fakescan 2 0
! grep -q "^ja$TAB" "$T/jq.so" && ok "jq que falha só na linha final parcial: a sessão não entra no estado" || bad "jq a meio: sessão registada no estado (rc2)"
# incremental: o estado já existe, a cauda é lida por um jq que falha
printf '\n' >> "$RJ/ja.jsonl"; fakescan 0 0; cp "$T/jq.so" "$T/jq.st"
mkmsg "$RJ/ja.jsonl" user "Falta decidir mais um" 2026-02-10T10:00:00Z; mkmsg "$RJ/ja.jsonl" user "Falta decidir outro" 2026-02-10T10:01:00Z
echo 0 > "$T/jqn"; PATH="$FB:$PATH" FAKE_FAIL_CALL=1 FAKE_EMIT=1 bash "$SCRIPT" --projects-root "$T/rootjq" --incluir-sessao-viva --cwd "$JQD" --state "$T/jq.st" --state-out "$T/jq.so" >"$T/jq.out" 2>/dev/null
[ ! -s "$T/jq.so" ] && ok "incremental com jq a falhar na cauda: o estado não avança (a próxima corrida volta a ler a cauda)" || bad "incremental: estado avançou com jq falhado"

echo "$PASS ok, $FAIL falhas"
[ "$FAIL" = 0 ]
