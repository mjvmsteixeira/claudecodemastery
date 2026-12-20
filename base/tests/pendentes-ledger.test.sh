#!/usr/bin/env bash
# Teste de base/lib/pendentes-ledger.sh com HOME apontado a um tmp.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$HERE/../lib/pendentes-ledger.sh"
SCAN="$HERE/../lib/pendentes-scan.sh"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
T="$(cd "$T" && pwd -P)"
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); echo "  ok   $1"; }
bad() { FAIL=$((FAIL+1)); echo "  FAIL $1"; }
REAL_HOME="$HOME"; REAL_ANTES="$(ls -la "$REAL_HOME/.prumo/pendentes" 2>&1)"
export HOME="$T/home"; mkdir -p "$HOME"
run() { "$BASH" "$SCRIPT" "$@"; }
b64() { printf '%s' "$1" | base64 | tr -d '\n'; }

# Caminho
p1="$(run path --cwd /a/b/api)"; p2="$(run path --cwd /c/d/api)"
[ "$p1" != "$p2" ] && ok "mesmo nome de pasta, caminhos diferentes, ledgers diferentes" || bad "ledgers colidem"
case "$p1" in "$HOME/.prumo/pendentes/api-"*.md) ok "prefixo api- dentro de ~/.prumo/pendentes";; *) bad "forma do caminho: $p1";; esac
printf '%s' "$p1" | grep -Eq '/api-[0-9a-f]{12}\.md$' && ok "sufixo são 12 hex" || bad "sufixo sha12"
[ "$(run path --cwd /a/b/api)" = "$p1" ] && ok "path é estável" || bad "path instável"
exp="$(printf '%s' /a/b/api | shasum -a 256 | cut -c1-12)"
[ "$p1" = "$HOME/.prumo/pendentes/api-$exp.md" ] && ok "sha12 do caminho absoluto" || bad "sha12 esperado $exp"

# Append
CWD="$T/proj"; mkdir -p "$CWD"
B1="Devíamos rodar a chave do vault-init ⏎ segunda linha"
B2="Falta decidir o destino dos backups"
B3="Ainda por fazer: migrar o DNS"
TSV="$(printf 's1\t2026-07-20\tuser\t%s\ns2\t2026-08-03\tassistant\t%s\ns3\t2026-09-01\tuser\t%s\n' "$(b64 "$B1")" "$(b64 "$B2")" "$(b64 "$B3")")"
L="$(run path --cwd "$CWD")"
[ ! -e "$L" ] && ok "ledger não existe antes" || bad "ledger pré-existente"
n="$(printf '%s\n' "$TSV" | run append --cwd "$CWD")"
[ "$n" = 3 ] && ok "primeira corrida: 3 itens novos" || bad "primeira corrida: '$n'"
[ "$(grep -c '^### p-' "$L")" = 3 ] && ok "3 itens no ficheiro" || bad "itens no ficheiro"
grep -q 'estado: por-triar · classe: — · confiança: —' "$L" && ok "formato do estado" || bad "formato do estado"
[ "$(grep -c 'confiança: — · papel: user · chave: [0-9a-f]\{16\}$' "$L")" = 2 ] && [ "$(grep -c 'confiança: — · papel: assistant · chave: ' "$L")" = 1 ] && ok "papel guardado na linha de metadados (2 user, 1 assistant)" || bad "papel em falta na linha de metadados"
grep -q '^- origem: s1 (2026-07-20) — 1 menção' "$L" && ok "formato da origem" || bad "formato da origem"
grep -q '^> Devíamos rodar a chave do vault-init$' "$L" && grep -q '^> segunda linha$' "$L" && ok "bloco inteiro em citação, uma linha por segmento" || bad "bloco inteiro"
BL="$(printf 'x%.0s' $(seq 1 400)) FIM"; printf 's8\t2026-10-02\tuser\t%s\n' "$(b64 "## Cabeçalho ⏎ cauda vault-init $BL")" | run append --cwd "$T/longo" >/dev/null
grep -q '^> cauda vault-init x.* FIM$' "$(run path --cwd "$T/longo")" && ok "bloco longo não é truncado" || bad "bloco longo truncado"
. "$SCAN"; k="$(printf '%s' "$B1" | bloco_chave)"
grep -q "^### p-${k:0:6} · " "$L" && ok "id = p- + 6 primeiros de bloco_chave" || bad "id"
grep -qi 'apagar' "$L" && grep -qi 'estado' "$L" && ok "cabeçalho explica editar/apagar" || bad "cabeçalho"
n="$(printf '%s\n' "$TSV" | run append --cwd "$CWD")"
[ "$n" = 0 ] && [ "$(grep -c '^### p-' "$L")" = 3 ] && ok "segunda corrida: 0 novos, sem duplicar" || bad "segunda corrida: '$n'"

# Edição à mão: estado mudado respeitado; bloco apagado volta; linha inválida não parte nada
sed -i.bak 's/estado: por-triar/estado: descartado/' "$L"; rm -f "$L.bak"
printf '### isto não é um item\nlixo\n' >> "$L"
n="$(printf '%s\n' "$TSV" | run append --cwd "$CWD")"; rc=$?
[ "$rc" = 0 ] && [ "$n" = 0 ] && grep -q 'estado: descartado' "$L" && [ "$(grep -c '^### p-' "$L")" = 3 ] && ok "linha inválida: sem falha, itens e estados intactos" || bad "linha inválida (rc=$rc n=$n)"
python3 -I - "$L" "${k:0:6}" <<'PY'
import sys,re
t=open(sys.argv[1],encoding="utf-8").read()
t=re.sub(r"### p-%s .*?(?=\n### |\Z)"%sys.argv[2],"",t,flags=re.S)
open(sys.argv[1],"w",encoding="utf-8").write(t)
PY
n="$(printf '%s\n' "$TSV" | run append --cwd "$CWD")"
[ "$n" = 1 ] && ok "item apagado à mão volta como novo" || bad "item apagado: '$n'"

# Ledger sem newline final
L2="$(run path --cwd "$T/outro")"; mkdir -p "$T/outro"; L2="$(run path --cwd "$T/outro")"
mkdir -p "$(dirname "$L2")"; printf 'sem newline' > "$L2"
n="$(printf '%s\n' "$TSV" | run append --cwd "$T/outro")"
[ "$n" = 3 ] && [ "$(grep -c '^### p-' "$L2")" = 3 ] && ok "ledger sem newline final: itens em linhas próprias" || bad "sem newline final"

# Neutralização de Cf
L3="$(run path --cwd "$T/cf")"; mkdir -p "$T/cf"
BCF="$(printf 'Falta decidir \xe2\x80\xaeoculto\xe2\x80\x8b texto\xe2\x80\xa8 # injectado')"
printf 's9\t2026-10-01\tuser\t%s\n' "$(b64 "$BCF")" | run append --cwd "$T/cf" >/dev/null
if python3 -I - "$L3" <<'PY'
import sys,unicodedata
t=open(sys.argv[1],encoding="utf-8").read()
sys.exit(1 if any(unicodedata.category(c) in ("Cf","Zl","Zp") for c in t) else 0)
PY
then ok "Cf (U+202E, U+200B) e separadores removidos do ledger"; else bad "Cf sobreviveu"; fi
grep -q 'Falta decidir oculto texto' "$L3" && ok "texto legível preservado" || bad "texto preservado"

# Nada é apagado; HOME real intocado
[ ! -e "$p1" ] && [ ! -e "$(dirname "$p1")/api-$exp.md" ] && ok "path não cria ficheiros" || bad "path criou $p1"
[ -d "$HOME/.prumo/pendentes" ] && ok "ledgers dentro do HOME de teste" || bad "HOME de teste"
[ "$(ls -la "$REAL_HOME/.prumo/pendentes" 2>&1)" = "$REAL_ANTES" ] && ok "pasta de ledgers do HOME real intocada" || bad "HOME real alterado"

# Bloco com cabeçalhos não parte a estrutura
L4="$(run path --cwd "$T/longo")"; [ "$(grep -sc "^## " "$L4")" = 0 ] && [ -s "$L4" ] && ok "cabeçalho dentro do bloco fica em citação" || bad "estrutura"

# Linhas recusadas: nomeadas em stderr, exit 1, as boas continuam
CWD5="$T/rec"; mkdir -p "$CWD5"
GOOD="$(b64 "Falta decidir a retenção dos logs")"
printf 'boa1\t2026-07-01\tuser\t%s\nlixo1\t2026-07-02\tuser\t%s\nvazia1\t2026-07-03\tuser\t%s\nsembloco1\t2026-07-04\tuser\n' "$GOOD" '!!!nao-e-base64!!!' "" | run append --cwd "$CWD5" >"$T/o5" 2>"$T/e5"; rc=$?
[ "$rc" = 1 ] && ok "linhas recusadas: exit 1" || bad "exit com linhas recusadas: $rc"
grep -q 'lixo1' "$T/e5" && grep -q 'vazia1' "$T/e5" && grep -q 'sembloco1' "$T/e5" && ok "cada linha recusada é nomeada em stderr" || bad "stderr: $(cat "$T/e5")"
[ "$(cat "$T/o5")" = 1 ] && [ "$(grep -c '^### p-' "$(run path --cwd "$CWD5")")" = 1 ] && ok "a linha boa foi registada apesar das recusadas" || bad "linha boa perdida"
printf 'ok1\t2026-07-01\tuser\t%s\n' "$GOOD" | run append --cwd "$CWD5" >/dev/null 2>&1; [ $? = 0 ] && ok "só linhas válidas: exit 0" || bad "exit 0 esperado"

# Colisão de id: dois blocos diferentes com o mesmo id de 6 hex
python3 -I - "$T/col" <<'PY'
import sys, hashlib, base64
seen = {}
i = 0
while True:
    b = "Fica em aberto o item número %d da lista" % i
    k = hashlib.sha256("".join(c for c in b if c.isalnum())[:200].encode()).hexdigest()
    if k[:6] in seen:
        open(sys.argv[1], "w").write(base64.b64encode(seen[k[:6]].encode()).decode() + "\n" + base64.b64encode(b.encode()).decode() + "\n")
        break
    seen[k[:6]] = b
    i += 1
PY
CA="$(sed -n 1p "$T/col")"; CB="$(sed -n 2p "$T/col")"; mkdir -p "$T/colcwd"
printf 'c1\t2026-07-01\tuser\t%s\nc2\t2026-07-02\tuser\t%s\n' "$CA" "$CB" | run append --cwd "$T/colcwd" >"$T/o6" 2>"$T/e6"; rc=$?
[ "$rc" = 1 ] && grep -q 'colisão' "$T/e6" && grep -q 'c2' "$T/e6" && [ "$(cat "$T/o6")" = 1 ] && ok "colisão de id: dita em stderr, exit 1, só o primeiro registado" || bad "colisão silenciosa (rc=$rc, stderr: $(cat "$T/e6"))"
printf 'c1\t2026-07-01\tuser\t%s\n' "$CA" | run append --cwd "$T/colcwd" >"$T/o6" 2>"$T/e6"; rc=$?
[ "$rc" = 0 ] && [ ! -s "$T/e6" ] && [ "$(cat "$T/o6")" = 0 ] && ok "repetição do mesmo bloco não é colisão: silêncio e exit 0" || bad "repetição tratada como colisão (rc=$rc)"

# Título cortado numa fronteira de palavra, com reticências
LONGO="Falta decidir se a rotação das chaves de assinatura passa a ser automática ou continua manual durante o próximo trimestre inteiro"
printf 'tt\t2026-07-01\tuser\t%s\nts\t2026-07-02\tuser\t%s\n' "$(b64 "$LONGO")" "$(b64 "Falta decidir o DNS")" | run append --cwd "$T/tit" >/dev/null
TL="$(run path --cwd "$T/tit")"
t1="$(grep '^### p-' "$TL" | sed -n 1p | sed 's/^### p-[0-9a-f]* · //')"
[ "${#t1}" -le 81 ] && case "$t1" in *…) true;; *) false;; esac && case "$LONGO" in "${t1%…} "*) true;; *) false;; esac && ok "título longo cortado numa palavra inteira, com …: '$t1'" || bad "título: '$t1'"
grep -q '^### p-[0-9a-f]* · Falta decidir o DNS$' "$TL" && ok "título curto fica intacto, sem …" || bad "título curto alterado"
MB="$(python3 -I -c 'print("á"*100)')"
printf 'mb\t2026-07-01\tuser\t%s\n' "$(b64 "$MB")" | LC_ALL=C run append --cwd "$T/mb" >/dev/null
python3 -I - "$(run path --cwd "$T/mb")" <<'PY' && ok "título sem espaços e multibyte: corte por carácter, UTF-8 válido" || bad "título multibyte"
import sys
t = [l for l in open(sys.argv[1], encoding="utf-8") if l.startswith("### p-")][0].rstrip("\n").split(" · ", 1)[1]
sys.exit(0 if t == "á" * 80 + "…" else 1)
PY

# Ordem: itens novos entram por data, não pela ordem da entrada
printf 'o3\t2026-12-06\tuser\t%s\no1\t2026-08-04\tuser\t%s\no2\t2026-10-24\tuser\t%s\n' "$(b64 "Falta decidir C")" "$(b64 "Falta decidir A")" "$(b64 "Falta decidir B")" | run append --cwd "$T/ord" >/dev/null
[ "$(grep '^- origem:' "$(run path --cwd "$T/ord")" | sed 's/^- origem: \([a-z0-9]*\) .*/\1/' | tr '\n' ' ')" = "o1 o2 o3 " ] && ok "itens novos ordenados por data" || bad "ordem: $(grep '^- origem:' "$(run path --cwd "$T/ord")" | tr '\n' ' ')"
printf 'o0\t2026-01-01\tuser\t%s\n' "$(b64 "Falta decidir Z")" | run append --cwd "$T/ord" >/dev/null
[ "$(grep '^- origem:' "$(run path --cwd "$T/ord")" | sed -n 4p | cut -c1-12)" = "- origem: o0" ] && ok "o que já lá está não é reordenado: o novo vai para o fim" || bad "append-only violado"

# ---- read e merge
# Fixture: 6 itens via append (um com `·` no corpo), lixo à mão, e um bloco de estado no fim do ficheiro.
CWD7="$T/rm"; mkdir -p "$CWD7"
RB1="Falta decidir A · com ponto médio · no corpo"
RB2="Falta decidir B"; RB3="Falta decidir C"; RB4="Falta decidir D"; RB5="Falta decidir E · e mais"; RB6="Falta decidir F"
{ i=1; for b in "$RB1" "$RB2" "$RB3" "$RB4" "$RB5" "$RB6"; do printf 'r%s\t2026-07-0%s\tuser\t%s\n' "$i" "$i" "$(b64 "$b")"; i=$((i+1)); done; } | run append --cwd "$CWD7" >/dev/null
LR="$(run path --cwd "$CWD7")"
# corpo com byte inválido e CR: tem de atravessar o merge intacto
python3 -I - "$LR" <<'PY'
import sys
p = sys.argv[1]; d = open(p, "rb").read()
for k in (b"C", b"E \xc2\xb7 e mais"):
    d = d.replace(b"> Falta decidir " + k + b"\n", b"> Falta decidir " + k + b"\n> linha com \xff e \r no fim\r\n", 1)
d += b"<!-- estado-varredura: x=1 -->\n"
open(p, "wb").write(d)
PY
id_de() { grep '^### p-' "$LR" | sed -n "$1p" | cut -c5-12; }
I1="$(id_de 1)"; I2="$(id_de 2)"; I3="$(id_de 3)"; I4="$(id_de 4)"; I5="$(id_de 5)"; I6="$(id_de 6)"

# read: 6 linhas, 5 campos, título com `·` inteiro, corpo com `·` não influencia
run read --cwd "$CWD7" >"$T/r1" 2>"$T/r1e"
[ "$(wc -l <"$T/r1" | tr -d ' ')" = 6 ] && [ ! -s "$T/r1e" ] && ok "read: 6 itens, sem avisos" || bad "read: $(wc -l <"$T/r1") linhas, stderr: $(cat "$T/r1e")"
[ "$(awk -F'\t' '{print NF}' "$T/r1" | sort -u)" = 5 ] && ok "read: cinco campos por linha (id estado classe confiança título)" || bad "read: nº de campos"
[ "$(sed -n 1p "$T/r1")" = "$(printf '%s\tpor-triar\t—\t—\t%s' "$I1" "$RB1")" ] && ok "read: título com ' · ' fica inteiro" || bad "read: linha 1 = $(sed -n 1p "$T/r1")"
# read com item malformado: os bons saem, aviso em stderr, exit 0
cp "$LR" "$T/lr.bom"
printf '### p-abcdef · sem metadados\n- origem: x\n\n### lixo\n' >> "$LR"
run read --cwd "$CWD7" >"$T/r2" 2>"$T/r2e"; rc=$?
[ "$rc" = 0 ] && [ "$(wc -l <"$T/r2" | tr -d ' ')" = 6 ] && grep -q 'malformado' "$T/r2e" && grep -q 'não é item' "$T/r2e" && ok "read: item malformado avisado em stderr, os 6 bons devolvidos, exit 0" || bad "read malformado (rc=$rc, $(wc -l <"$T/r2") linhas, stderr: $(cat "$T/r2e"))"
cp "$T/lr.bom" "$LR"
run read --cwd "$T/nao-existe" >/dev/null 2>&1; [ $? = 0 ] && [ ! -e "$(run path --cwd "$T/nao-existe")" ] && ok "read sem ledger: exit 0 e não cria nada" || bad "read sem ledger"

# merge: muda o estado de um item; o resto fica byte-idêntico (cmp nas partes que não mudaram)
cp "$LR" "$T/antes"
n="$(printf '%s\testado\taberto\n%s\tclasse\tcompromisso\n%s\tconfiança\talta\n' "$I3" "$I3" "$I3" | run merge --cwd "$CWD7")"
[ "$n" = 1 ] && ok "merge: três campos do mesmo item contam como 1 item alterado" || bad "merge: contador '$n'"
python3 -I - "$T/antes" "$LR" "$I3" <<'PY' && ok "merge: bytes antes e depois do item nomeado idênticos (cmp por intervalo), item alterado só na linha de metadados" || bad "merge: preservação byte a byte falhou"
import sys, re
a = open(sys.argv[1], "rb").read(); b = open(sys.argv[2], "rb").read(); id_ = sys.argv[3].encode()
ini = a.index(b"### " + id_ + b" ")
fim = a.index(b"\n### ", ini) + 1
cauda = len(a) - fim
assert b[:ini] == a[:ini], "prefixo"
assert b[len(b) - cauda:] == a[fim:], "sufixo"
ia, ib = a[ini:fim], b[ini:len(b) - cauda]
assert ia != ib
# dentro do item: só a linha de metadados muda; o corpo (com \xff e \r) é igual
assert ia[ia.index(b"- bloco:"):] == ib[ib.index(b"- bloco:"):], "corpo"
assert ia.split(b"\n")[0] == ib.split(b"\n")[0], "cabeçalho"
assert b"\xff" in ib and b"\r\n" in ib and b"<!-- estado-varredura: x=1 -->" in b
PY
for i in 1 2 4 5 6; do eval "id=\$I$i"; python3 -I - "$T/antes" "$LR" "$id" <<'PY' || bad "item $id não ficou byte-idêntico"
import sys
def item(f, id_):
    d = open(f, "rb").read(); i = d.index(b"### " + id_.encode() + b" ")
    j = d.find(b"\n### ", i); return d[i:] if j < 0 else d[i:j + 1]
sys.exit(0 if item(sys.argv[1], sys.argv[3]) == item(sys.argv[2], sys.argv[3]) else 1)
PY
done; ok "merge: os 5 itens não nomeados byte-idênticos um a um"
[ "$(awk '/^### /{exit} {print}' "$T/antes" | cksum)" = "$(awk '/^### /{exit} {print}' "$LR" | cksum)" ] && ok "merge: cabeçalho do ficheiro intacto" || bad "cabeçalho do ficheiro"
[ -f "$LR.anterior" ] && cmp -s "$LR.anterior" "$T/antes" && ok "merge: cópia do ledger anterior em .anterior, igual ao original" || bad "sem cópia anterior"
[ "$(run read --cwd "$CWD7" | awk -F'\t' -v i="$I3" '$1==i{print $2 "|" $3 "|" $4}')" = "aberto|compromisso|alta" ] && ok "merge: read devolve o estado, classe e confiança novos" || bad "read após merge"

# Idempotência: repetir o mesmo merge não altera nada, não duplica e não reescreve
cp "$LR" "$T/dep1"; rm -f "$LR.anterior"
n="$(printf '%s\testado\taberto\n%s\tclasse\tcompromisso\n' "$I3" "$I3" | run merge --cwd "$CWD7")"
[ "$n" = 0 ] && cmp -s "$LR" "$T/dep1" && [ ! -e "$LR.anterior" ] && [ "$(grep -c '^### p-' "$LR")" = 6 ] && ok "merge repetido: 0 alterados, ficheiro igual, sem nova cópia, sem duplicar" || bad "merge repetido (n=$n)"

# Recusas: resolvido sem prova, descartado sem razão: exit 2 e NADA escrito (nem a cópia)
cp "$LR" "$T/pre"
printf '%s\testado\tresolvido\n' "$I1" | run merge --cwd "$CWD7" >"$T/m1" 2>"$T/m1e"; rc=$?
[ "$rc" = 2 ] && cmp -s "$LR" "$T/pre" && [ ! -e "$LR.anterior" ] && grep -q 'prova' "$T/m1e" && ok "resolvido sem prova: recusado (exit 2), ficheiro intacto, nada escrito" || bad "resolvido sem prova (rc=$rc)"
printf '%s\testado\tdescartado\n' "$I1" | run merge --cwd "$CWD7" >/dev/null 2>"$T/m2e"; rc=$?
grep -q -- '- razão: <texto>' "$T/m2e" && grep -q 'mesmo lote' "$T/m2e" && ok "mensagem de recusa diz onde escrever a razão" || bad "mensagem sem saída: $(cat "$T/m2e")"
printf '%s\testado\tresolvido\n' "$I1" | run merge --cwd "$CWD7" >/dev/null 2>"$T/m2p"; grep -q -- '- prova: <texto>' "$T/m2p" && ok "mensagem de recusa diz onde escrever a prova" || bad "mensagem da prova"
[ "$rc" = 2 ] && cmp -s "$LR" "$T/pre" && [ ! -e "$LR.anterior" ] && grep -q 'razão' "$T/m2e" && ok "descartado sem razão: recusado (exit 2), ficheiro intacto" || bad "descartado sem razão (rc=$rc)"
printf '%s\testado\tresolvido\n%s\tprova\t   \n' "$I1" "$I1" | run merge --cwd "$CWD7" >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] && cmp -s "$LR" "$T/pre" && ok "prova só com espaços não conta como prova" || bad "prova vazia aceite (rc=$rc)"
# recusa atómica: um lote com um item válido e um inválido não aplica o válido
printf '%s\tclasse\tcompromisso\n%s\testado\tresolvido\n' "$I2" "$I1" | run merge --cwd "$CWD7" >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] && cmp -s "$LR" "$T/pre" && ok "lote com uma recusa: o item válido também não é aplicado" || bad "lote parcial (rc=$rc)"
printf '%s\testado\tindeterminado\n' "$I1" | run merge --cwd "$CWD7" >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] && cmp -s "$LR" "$T/pre" && ok "indeterminado não é estado do ledger: recusado" || bad "indeterminado aceite (rc=$rc)"
printf 'p-ffffff\testado\taberto\n' | run merge --cwd "$CWD7" >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] && cmp -s "$LR" "$T/pre" && ok "id inexistente: recusado, nada escrito" || bad "id inexistente (rc=$rc)"
printf '%s\tpapel\tassistant\n' "$I1" | run merge --cwd "$CWD7" >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] && cmp -s "$LR" "$T/pre" && ok "campo não alterável (papel): recusado" || bad "campo papel (rc=$rc)"
printf 'lixo sem tabs\n' | run merge --cwd "$CWD7" >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] && cmp -s "$LR" "$T/pre" && ok "linha de entrada malformada: recusada, nada escrito" || bad "entrada malformada (rc=$rc)"

# O lado positivo: com prova passa; com razão passa
n="$(printf '%s\testado\tresolvido\n%s\tprova\tteste verde em CI\n' "$I1" "$I1" | run merge --cwd "$CWD7" 2>"$T/m3e")"
[ "$n" = 1 ] && grep -q '^- prova: teste verde em CI$' "$LR" && [ "$(run read --cwd "$CWD7" | awk -F'\t' -v i="$I1" '$1==i{print $2}')" = resolvido ] && ok "resolvido com prova no mesmo lote: passa, linha '- prova:' gravada" || bad "resolvido com prova (n=$n, $(cat "$T/m3e"))"
n="$(printf '%s\testado\tdescartado\n%s\trazão\tfora do âmbito do projecto\n' "$I2" "$I2" | run merge --cwd "$CWD7")"
[ "$n" = 1 ] && grep -q '^- razão: fora do âmbito do projecto$' "$LR" && ok "descartado com razão: passa" || bad "descartado com razão (n=$n)"
# prova já no item: um merge posterior que só mexe noutro campo não é recusado
n="$(printf '%s\tclasse\trisco\n' "$I1" | run merge --cwd "$CWD7")"; [ "$n" = 1 ] && ok "item resolvido com prova já gravada aceita outros campos" || bad "prova existente ignorada (n=$n)"
# retirar a prova de um resolvido é recusado
cp "$LR" "$T/pre2"
printf '%s\tprova\t\n' "$I1" | run merge --cwd "$CWD7" >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] && cmp -s "$LR" "$T/pre2" && ok "apagar a prova de um resolvido: recusado" || bad "prova apagada (rc=$rc)"

# Reabertura: resolvido -> aberto ganha reaberto: <data>; a prova antiga fica
HOJE="$(date +%F)"
n="$(printf '%s\testado\taberto\n' "$I1" | run merge --cwd "$CWD7")"
[ "$n" = 1 ] && grep -q "^- reaberto: $HOJE\$" "$LR" && [ "$(run read --cwd "$CWD7" | awk -F'\t' -v i="$I1" '$1==i{print $2}')" = aberto ] && grep -q '^- prova-anterior: teste verde em CI$' "$LR" && ! grep -q '^- prova: teste verde em CI$' "$LR" && ok "resolvido -> aberto: fica aberto, ganha '- reaberto: <data>' e a prova passa a prova-anterior" || bad "reabertura (n=$n)"
n="$(printf '%s\testado\taberto\n' "$I1" | run merge --cwd "$CWD7")"
[ "$n" = 0 ] && [ "$(grep -c '^- reaberto:' "$LR")" = 1 ] && ok "reabrir de novo um item já aberto: sem segunda linha reaberto" || bad "reaberto duplicado (n=$n)"
printf '%s\testado\tresolvido\n%s\tprova\tbis\n' "$I1" "$I1" | run merge --cwd "$CWD7" >/dev/null
printf '%s\testado\taberto\n' "$I1" | run merge --cwd "$CWD7" >/dev/null
[ "$(grep -c '^- reaberto:' "$LR")" = 1 ] && ok "segunda reabertura do mesmo item: uma só linha reaberto (actualizada)" || bad "reaberto acumulado"

# Ledger real do tamanho do verdadeiro: 120 itens, um nomeado, o resto igual
CWD8="$T/grande"; mkdir -p "$CWD8"
python3 -I - "$T/grande.tsv" <<'PY'
import sys, base64
with open(sys.argv[1], "w") as f:
    for i in range(120):
        b = "Falta decidir o ponto %d da lista · com separador %s" % (i, "x" * (i % 40))
        f.write("g%d\t2026-07-%02d\tuser\t%s\n" % (i, 1 + i % 28, base64.b64encode(b.encode()).decode()))
PY
run append --cwd "$CWD8" <"$T/grande.tsv" >/dev/null; LG="$(run path --cwd "$CWD8")"
cp "$LG" "$T/g.antes"; G60="$(grep '^### p-' "$LG" | sed -n 60p | cut -c5-12)"
printf '%s\testado\taberto\n' "$G60" | run merge --cwd "$CWD8" >/dev/null
python3 -I - "$T/g.antes" "$LG" <<'PY' && ok "120 itens: exactamente 1 mudou, 119 itens e todo o resto byte-idênticos" || bad "ledger grande"
import sys
a = open(sys.argv[1], "rb").read().split(b"\n### "); b = open(sys.argv[2], "rb").read().split(b"\n### ")
assert len(a) == len(b)
d = [i for i in range(len(a)) if a[i] != b[i]]
assert len(d) == 1, d
PY

# Ledger que é symlink: o merge escreve no alvo e o link sobrevive
CWD9="$T/sl"; mkdir -p "$CWD9" "$T/alvo"; LS="$(run path --cwd "$CWD9")"; mkdir -p "$(dirname "$LS")"
printf 's1\t2026-07-01\tuser\t%s\n' "$(b64 "Falta decidir S")" | run append --cwd "$CWD9" >/dev/null
mv "$LS" "$T/alvo/real.md"; ln -s "$T/alvo/real.md" "$LS"
IS="$(grep '^### p-' "$T/alvo/real.md" | cut -c5-12)"
n="$(printf '%s\tclasse\tinfra\n' "$IS" | run merge --cwd "$CWD9")"
[ "$n" = 1 ] && [ -L "$LS" ] && [ ! -L "$T/alvo/real.md" ] && grep -q 'classe: infra' "$T/alvo/real.md" && [ -f "$T/alvo/real.md.anterior" ] && [ ! -e "$LS.novo" ] && ok "ledger symlink: o alvo recebe a alteração, o link sobrevive, .anterior ao lado do alvo" || bad "symlink (n=$n)"
printf 'h\t2026-07-01\tuser\t%s\n' "$(b64 "Falta decidir H")" | run append --cwd "$T/novo-cab" >/dev/null
grep -q -- '- razão: <texto>' "$(run path --cwd "$T/novo-cab")" && ok "cabeçalho de ledger novo diz o formato da razão" || bad "cabeçalho sem formato da razão"

# state: bloco de estado da varredura incremental
CWD8="$T/st"; mkdir -p "$CWD8"; TAB="$(printf '\t')"
{ i=1; for b in "Falta decidir S1" "Falta decidir S2" "Falta decidir S3"; do printf 's%s\t2026-08-0%s\tuser\t%s\n' "$i" "$i" "$(b64 "$b")"; i=$((i+1)); done; } | run append --cwd "$CWD8" >/dev/null
L8="$(run path --cwd "$CWD8")"
H64="$(printf 'a%.0s' $(seq 1 64))"; F16="0123456789abcdef"
ROWS1="$(printf 's1\t4\t100\t%s\t%s\ns2\t6\t200\t%s\t%s\n' "$H64" "$F16" "$H64" "$F16")"
run state --cwd "$CWD8" >"$T/s0" 2>"$T/s0e"; [ $? = 0 ] && [ ! -s "$T/s0" ] && [ ! -s "$T/s0e" ] && ok "state: ledger sem bloco -> vazio, exit 0, sem aviso (= nunca varri)" || bad "state sem bloco"
run state --cwd "$T/sem-ledger" >"$T/s0" 2>/dev/null; [ $? = 0 ] && [ ! -s "$T/s0" ] && [ ! -e "$(run path --cwd "$T/sem-ledger")" ] && ok "state sem ledger: vazio, exit 0, não cria nada" || bad "state sem ledger"
printf '%s\n' "$ROWS1" | run state --cwd "$T/sem-ledger" --write >/dev/null 2>&1; [ $? = 1 ] && [ ! -e "$(run path --cwd "$T/sem-ledger")" ] && ok "state --write sem ledger: exit 1, não cria nada" || bad "state --write sem ledger"
cp "$L8" "$T/st.antes"
printf '%s\n' "$ROWS1" | run state --cwd "$CWD8" --write; [ $? = 0 ] && ok "state --write: exit 0" || bad "state --write"
[ "$(run state --cwd "$CWD8")" = "$ROWS1" ] && ok "state: o que se escreve é o que se lê" || bad "state round-trip"
python3 -I - "$T/st.antes" "$L8" <<'PY' && ok "state --write: tudo o que havia fica byte a byte igual; o bloco entra no fim" || bad "state --write alterou bytes existentes"
import sys
a = open(sys.argv[1], "rb").read(); b = open(sys.argv[2], "rb").read()
assert b.startswith(a), "prefixo alterado"
assert b[len(a):].startswith(b"<!-- estado-varredura\n") and b.endswith(b"\n-->\n"), "bloco"
PY
[ "$(run read --cwd "$CWD8" 2>&1 | wc -l | tr -d ' ')" = 3 ] && [ "$(run read --cwd "$CWD8" 2>&1 >/dev/null | wc -c | tr -d ' ')" = 0 ] && ok "read continua a ver 3 itens, sem avisos, com o bloco no ficheiro" || bad "read com bloco"
cp "$L8" "$T/st.um"
printf '%s\n' "$ROWS1" | run state --cwd "$CWD8" --write; cmp -s "$L8" "$T/st.um" && ok "state --write do mesmo conteúdo: ficheiro idêntico (idempotente)" || bad "state --write não idempotente"
printf 's3\t2\t50\t%s\t%s\ns1\t9\t300\t%s\t%s\n' "$H64" "$F16" "$H64" "$F16" | run state --cwd "$CWD8" --write
[ "$(run state --cwd "$CWD8" | cut -f1,2,3 | tr '\t' ':' | tr '\n' ' ')" = "s1:9:300 s2:6:200 s3:2:50 " ] && ok "state --write funde: actualiza s1, acrescenta s3, mantém s2 que não veio no lote" || bad "fusão: $(run state --cwd "$CWD8" | cut -f1,2,3 | tr '\t' ':' | tr '\n' ' ')"
[ "$(grep -c '^<!-- estado-varredura' "$L8")" = 1 ] && ok "state --write: um só bloco" || bad "blocos duplicados"

# state e merge, nos dois sentidos
IDS8="$(grep '^### p-' "$L8" | cut -c5-12)"; ID8L="$(printf '%s\n' "$IDS8" | tail -1)"; ID8F="$(printf '%s\n' "$IDS8" | head -1)"
cp "$L8" "$T/st.m0"; ST_ANTES="$(run state --cwd "$CWD8")"
printf '%s\testado\taberto\n%s\tclasse\tinfra\n' "$ID8L" "$ID8L" | run merge --cwd "$CWD8" >/dev/null
[ "$(run state --cwd "$CWD8")" = "$ST_ANTES" ] && [ "$(grep -c '^<!-- estado-varredura' "$L8")" = 1 ] && ok "merge no último item depois de um state: o bloco e as linhas de estado sobrevivem" || bad "merge destruiu o estado"
run read --cwd "$CWD8" >"$T/r8" 2>"$T/r8e"; [ "$(wc -l < "$T/r8" | tr -d ' ')" = 3 ] && [ ! -s "$T/r8e" ] && awk -F'\t' -v i="$ID8L" '$1==i && $2=="aberto" && $3=="infra" {f=1} END{exit !f}' "$T/r8" && ok "read depois do merge: 3 itens, o último com o estado novo" || bad "read depois do merge"
printf '%s\tprova\tverificado à mão\n%s\testado\tresolvido\n' "$ID8L" "$ID8L" | run merge --cwd "$CWD8" >/dev/null
[ "$(run state --cwd "$CWD8")" = "$ST_ANTES" ] && ok "segundo merge no último item (com a linha de prova inserida): estado intacto" || bad "segundo merge"
printf '%s\testado\taberto\n' "$ID8F" | run merge --cwd "$CWD8" >/dev/null
[ "$(run state --cwd "$CWD8")" = "$ST_ANTES" ] && ok "merge num item que não é o último: estado intacto" || bad "merge no primeiro"
cp "$L8" "$T/st.m1"
printf 's9\t3\t10\t%s\t%s\n' "$H64" "$F16" | run state --cwd "$CWD8" --write
python3 -I - "$T/st.m1" "$L8" <<'PY' && ok "state depois de um merge: só o bloco muda, o resto byte a byte igual" || bad "state depois do merge tocou noutros bytes"
import sys
a = open(sys.argv[1], "rb").read(); b = open(sys.argv[2], "rb").read()
i = a.index(b"<!-- estado-varredura\n"); j = b.index(b"<!-- estado-varredura\n")
assert a[:i] == b[:j], "antes do bloco"
assert b"s9\t3" in b[j:] and b"s1\t9" in b[j:]
PY
run read --cwd "$CWD8" 2>&1 | grep -c . | grep -qx 3 && ok "read depois do state: continua a ver 3 itens" || bad "read depois do state"
# append depois de um state: os itens novos ficam depois do bloco; um state seguinte recoloca-o no fim
printf 's4\t2026-08-04\tuser\t%s\n' "$(b64 "Falta decidir S4")" | run append --cwd "$CWD8" >/dev/null
[ "$(run state --cwd "$CWD8" | wc -l | tr -d ' ')" = 4 ] && ok "append depois de um state: o estado continua legível (4 linhas)" || bad "state depois do append"
printf 's4\t2\t10\t%s\t%s\n' "$H64" "$F16" | run state --cwd "$CWD8" --write
[ "$(tail -n1 "$L8")" = "-->" ] && [ "$(grep -c '^<!-- estado-varredura' "$L8")" = 1 ] && [ "$(run read --cwd "$CWD8" 2>&1 | wc -l | tr -d ' ')" = 4 ] && ok "state --write recoloca o bloco no fim, depois do item acrescentado; read vê 4 itens" || bad "recolocação do bloco"

# recusas: nada é escrito
cp "$L8" "$T/st.rec"
for ruim in "s1\t1\t1" "s1\tx\t1\t$H64\t$F16" "s/1\t1\t1\t$H64\t$F16" "s1\t1\t1\tZZ\t$F16" "s1\t1\t1\t$H64\tg" "s1\t1\t1\t$H64\t$F16\textra"; do
  printf "$ruim\n" | run state --cwd "$CWD8" --write >/dev/null 2>"$T/rec.e"; rc=$?
  { [ "$rc" = 2 ] && cmp -s "$L8" "$T/st.rec" && [ ! -e "$L8.novo" ]; } || bad "state recusou mal: $(printf "$ruim" | cut -c1-30) (rc=$rc)"
done; ok "state --write: 6 linhas inválidas recusadas com exit 2, ficheiro intocado"
printf 's1\t1\t1\t%s\t%s\n-->\n' "$H64" "$F16" | run state --cwd "$CWD8" --write >/dev/null 2>&1; [ $? = 2 ] && cmp -s "$L8" "$T/st.rec" && ok "linha '-->' no lote: recusada (não pode fechar o bloco)" || bad "-->"
run state --cwd "$CWD8" --write </dev/null; cmp -s "$L8" "$T/st.rec" && ok "state --write sem linhas: não toca no ficheiro" || bad "state --write vazio"
printf '<!-- estado-varredura\nzz\t1\t1\tab\tcd\n' >> "$L8"; cp "$L8" "$T/st.sf"
printf 's1\t1\t1\t%s\t%s\n' "$H64" "$F16" | run state --cwd "$CWD8" --write >/dev/null 2>&1; [ $? = 2 ] && cmp -s "$L8" "$T/st.sf" && ok "bloco sem fecho: --write recusa e não toca (não come itens)" || bad "bloco sem fecho"
cp "$T/st.rec" "$L8"
run state --cwd "$CWD8" --bogus >/dev/null 2>&1; [ $? = 2 ] && run read --cwd "$CWD8" --write >/dev/null 2>&1; [ $? = 2 ] && ok "--write só existe em state" || bad "--write fora do state"
[ "$(ls -la "$REAL_HOME/.prumo/pendentes" 2>&1)" = "$REAL_ANTES" ] && ok "state: pasta de ledgers do HOME real intocada" || bad "HOME real alterado por state"

# C1: o `predicado` é validado no merge (o texto sai do ledger para a linha de comando)
CWD10="$T/pred"; mkdir -p "$CWD10"
printf 'q1\t2026-07-01\tuser\t%s\n' "$(b64 "Falta decidir P")" | run append --cwd "$CWD10" >/dev/null
L10="$(run path --cwd "$CWD10")"; IP="$(grep '^### p-' "$L10" | head -1 | cut -c5-12)"
n="$(printf '%s\tpredicado\tmeaning=open-on-success; cmd=test -e caminho/ficheiro.txt\n' "$IP" | run merge --cwd "$CWD10" 2>/dev/null)"
[ "$n" = 1 ] && grep -qx -- '- predicado: meaning=open-on-success; cmd=test -e caminho/ficheiro.txt' "$L10" && ok "predicado legítimo (com o ';' do formato) passa e fica gravado" || bad "predicado legítimo recusado (n=$n)"
n="$(printf '%s\tpredicado\tmeaning=open-on-failure; cmd=git grep -q citacao HEAD -- base/CHANGELOG.md\n' "$IP" | run merge --cwd "$CWD10" 2>/dev/null)"
[ "$n" = 1 ] && ok "predicado do confronto (git grep -q ... HEAD -- registo) passa" || bad "predicado do confronto (n=$n)"
cp "$L10" "$T/pred.pre"
MALS=('x; touch /tmp/MARCADOR' 'x & touch /tmp/MARCADOR' 'x | tee f' 'x > f' 'x < f' 'x `id`' 'x $(id)' 'x ${HOME}' 'x $HOME' '~/f' 'x ~/f' 'x ~')
for mal in "${MALS[@]}"; do
  printf '%s\tpredicado\tmeaning=open-on-success; cmd=test -e %s\n' "$IP" "$mal" | run merge --cwd "$CWD10" >/dev/null 2>"$T/pred.e"; rc=$?
  [ "$rc" = 2 ] && cmp -s "$L10" "$T/pred.pre" && grep -q 'metacarácter' "$T/pred.e" && ok "predicado com '$mal': recusado (exit 2), ficheiro intacto" || bad "predicado com '$mal' (rc=$rc)"
done
NLV="$(printf 'meaning=open-on-success; cmd=test -e x\nrm y')"
printf '%s\tpredicado\t%s\n' "$IP" "$NLV" | run merge --cwd "$CWD10" >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] && cmp -s "$L10" "$T/pred.pre" && ok "predicado com nova linha: a segunda linha não é um registo (exit 2, intacto)" || bad "predicado com nova linha (rc=$rc)"
for fmt in 'test -e x' 'meaning=talvez; cmd=test -e x' 'meaning=open-on-success; cmd=' 'meaning=open-on-success cmd=test -e x'; do
  printf '%s\tpredicado\t%s\n' "$IP" "$fmt" | run merge --cwd "$CWD10" >/dev/null 2>&1; rc=$?
  [ "$rc" = 2 ] && cmp -s "$L10" "$T/pred.pre" && ok "predicado fora da forma '$fmt': recusado, intacto" || bad "forma '$fmt' (rc=$rc)"
done
printf '%s\tpredicado\t\n' "$IP" | run merge --cwd "$CWD10" >/dev/null 2>&1; rc=$?
[ "$rc" = 0 ] && ! grep -q '^- predicado:' "$L10" && ok "predicado vazio continua a apagar a linha" || bad "apagar predicado (rc=$rc)"
# a asserção morre sem a validação: o mesmo merge, num script sem as linhas do predicado, grava o texto perigoso
MUT="$T/mut"; mkdir -p "$MUT"; cp "$HERE/../lib/pendentes-scan.sh" "$MUT/"
python3 -I - "$SCRIPT" "$MUT/pendentes-ledger.sh" <<'PY'
import sys,re
s=open(sys.argv[1],encoding="utf-8").read()
i=s.index('    if campo == "predicado" and valor:'); j=s.index("    pedido.setdefault")
open(sys.argv[2],"w",encoding="utf-8").write(s[:i]+s[j:])
PY
printf '%s\tpredicado\tmeaning=open-on-success; cmd=test -e x; touch /tmp/MARCADOR\n' "$IP" | "$BASH" "$MUT/pendentes-ledger.sh" merge --cwd "$CWD10" >/dev/null 2>&1
grep -q 'touch /tmp/MARCADOR' "$L10" && ok "mutante sem a validação grava o predicado perigoso (a asserção depende do código novo)" || bad "o mutante não prova nada"

# I1: o cabeçalho de um ledger existente é reparado, só essa linha
CWD11="$T/cab"; mkdir -p "$CWD11"
printf 'c1\t2026-07-01\tuser\t%s\n' "$(b64 "Falta decidir H")" | run append --cwd "$CWD11" >/dev/null
L11="$(run path --cwd "$CWD11")"
VELHA='> Apagar um bloco faz o item voltar na corrida seguinte, como novo: o ledger é a memória.'
python3 -I - "$L11" "$VELHA" <<'PY'
import sys
p,v=sys.argv[1],sys.argv[2]
L=open(p,encoding="utf-8").read().split("\n")
i=next(k for k,l in enumerate(L) if l.startswith("> Apagar um bloco"))
L[i]=v
L.insert(L.index(next(l for l in L if l.startswith("### "))) + 2, "> " + v[2:])
open(p,"w",encoding="utf-8").write("\n".join(L))
PY
grep -qxF -- "$VELHA" "$L11" || bad "fixture sem a frase antiga"
cp "$L11" "$T/cab.pre"
printf 'c2\t2026-07-02\tuser\t%s\n' "$(b64 "Falta decidir I")" | run append --cwd "$CWD11" >/dev/null
! grep -q 'faz o item voltar' <(sed '/^### /,$d' "$L11") && sed '/^### /,$d' "$L11" | grep -q 'Apagar um bloco não o recupera' && ok "ledger com a frase antiga: o append repara o cabeçalho" || bad "cabeçalho não reparado"
[ "$(grep -cF -- "$VELHA" "$L11")" = 1 ] && ok "a mesma linha dentro de um item (corpo citado) não é tocada" || bad "o corpo de um item foi alterado"
python3 -I - "$T/cab.pre" "$L11" <<'PY' && ok "cabeçalho reparado: o resto do ficheiro (antes do novo item) byte a byte igual" || bad "reparação tocou em mais do que a linha"
import sys
a=open(sys.argv[1],"rb").read().split(b"\n"); b=open(sys.argv[2],"rb").read().split(b"\n")
n=len(a)-1
dif=[i for i in range(n) if a[i]!=b[i]]
sys.exit(0 if len(dif)==1 and a[dif[0]].startswith(b"> Apagar um bloco faz") and b[dif[0]].startswith(b"> Apagar um bloco n") else 1)
PY
cp "$L11" "$T/cab.pos"
printf 'c3\t2026-07-03\tuser\t%s\n' "$(b64 "Falta decidir J")" | run append --cwd "$CWD11" >/dev/null
[ "$(sed '/^### p-/,$d' "$T/cab.pos" | cksum)" = "$(sed '/^### p-/,$d' "$L11" | cksum)" ] && ok "ledger já corrigido: o cabeçalho não muda" || bad "cabeçalho corrigido alterado"

# I2: o aviso de itens malformados vem do `read` (a skill não o descarta)
CWD12="$T/mal"; mkdir -p "$CWD12"
printf 'm1\t2026-07-01\tuser\t%s\n' "$(b64 "Falta decidir K")" | run append --cwd "$CWD12" >/dev/null
printf '### p-abcdef · sem metadados\n- origem: x\n\n' >> "$(run path --cwd "$CWD12")"
run read --cwd "$CWD12" 2>&1 >/dev/null | grep -c 'item malformado' | grep -qx 1 && ok "read: um item malformado dá exactamente uma linha 'item malformado' em stderr (é o que a skill conta)" || bad "aviso de malformado"

# ---- promovido, destino e agrupamento (fase 4)
CWD9="$T/promo"; mkdir -p "$CWD9"
printf 'q1\t2026-07-01\tuser\t%s\nq2\t2026-08-02\tassistant\t%s\nq3\t2026-09-03\tuser\t%s\nq4\t2026-09-04\tuser\t%s\n' "$(b64 "Falta rodar o token do vault-init")" "$(b64 "Ainda por fazer: o token do vault-init no histórico")" "$(b64 "Falta decidir o DNS")" "$(b64 "Falta decidir os backups")" | run append --cwd "$CWD9" >/dev/null
L9="$(run path --cwd "$CWD9")"
Q1="$(grep '^### p-' "$L9" | sed -n 1p | cut -c5-12)"; Q2="$(grep '^### p-' "$L9" | sed -n 2p | cut -c5-12)"; Q3="$(grep '^### p-' "$L9" | sed -n 3p | cut -c5-12)"; Q4="$(grep '^### p-' "$L9" | sed -n 4p | cut -c5-12)"
sed '/^### /,$d' "$L9" | grep -q 'o destino de `promovido` vai em `- destino: <texto>`' && ok "cabeçalho de um ledger novo diz onde vai o destino de promovido" || bad "cabeçalho sem promovido"
cp "$L9" "$T/q.pre"
printf '%s\testado\tpromovido\n' "$Q1" | run merge --cwd "$CWD9" >/dev/null 2>"$T/q1e"; rc=$?
[ "$rc" = 2 ] && cmp -s "$L9" "$T/q.pre" && [ ! -e "$L9.anterior" ] && grep -q 'destino' "$T/q1e" && ok "promovido sem destino: recusado (exit 2), ficheiro intacto, nada escrito" || bad "promovido sem destino (rc=$rc)"
grep -q -- '- destino: <ficheiro e entrada>' "$T/q1e" && ok "mensagem de recusa diz onde escrever o destino" || bad "mensagem do destino"
printf '%s\testado\tpromovido\n%s\tdestino\t   \n' "$Q1" "$Q1" | run merge --cwd "$CWD9" >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] && cmp -s "$L9" "$T/q.pre" && ok "promovido com destino em branco: recusado" || bad "destino em branco (rc=$rc)"
printf '%s\tdestino\tBACKLOG.md · B14\n' "$Q1" | run merge --cwd "$CWD9" >/dev/null 2>&1; printf '%s\testado\tpromovido\n' "$Q1" | run merge --cwd "$CWD9" >/dev/null 2>&1; rc=$?
[ "$rc" = 0 ] && ok "promovido com destino já gravado no item: passa" || bad "destino já gravado (rc=$rc)"
printf '%s\tdestino\t\n' "$Q1" | run merge --cwd "$CWD9" >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] && grep -q '^- destino: BACKLOG.md · B14$' "$L9" && ok "apagar o destino de um promovido: recusado" || bad "destino apagado (rc=$rc)"
n="$(printf '%s\testado\tpromovido\n%s\tdestino\tdocs/decisions/README.md · 2026-12-19-dns\n' "$Q3" "$Q3" | run merge --cwd "$CWD9")"
[ "$n" = 1 ] && [ "$(run read --cwd "$CWD9" | awk -F'\t' -v i="$Q3" '$1==i{print $2}')" = promovido ] && grep -q '^- destino: docs/decisions/README.md · 2026-12-19-dns$' "$L9" && ok "promovido com destino no mesmo lote: passa, linha '- destino:' gravada, read mostra promovido" || bad "promovido no mesmo lote (n=$n)"
printf '%s\testado\tpromovido\n%s\tdestino\tx\n' "$Q2" "$Q2" | PATH="$PATH" run merge --cwd "$CWD9" >/dev/null 2>&1; rc=$?
[ "$rc" = 0 ] && ok "promovido é um estado válido do ledger" || bad "estado promovido recusado"
# Reabertura de um promovido: o destino antigo passa a destino-anterior e já não satisfaz a guarda
printf '%s\testado\taberto\n' "$Q2" | run merge --cwd "$CWD9" >/dev/null
grep -A6 "^### $Q2" "$L9" | grep -q '^- destino-anterior: x$' && ! grep -A6 "^### $Q2" "$L9" | grep -q '^- destino: x$' && grep -A6 "^### $Q2" "$L9" | grep -q "^- reaberto: $(date +%F)\$" && ok "promovido -> aberto: ganha reaberto, o destino passa a destino-anterior" || bad "reabertura de promovido"
printf '%s\testado\tpromovido\n' "$Q2" | run merge --cwd "$CWD9" >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] && ok "promovido de novo sem destino novo: recusado (o anterior não conta)" || bad "destino-anterior satisfez a guarda (rc=$rc)"

# Agrupamento: assunto na cabeça, grupo nos membros
printf '%s\tassunto\tRodar o token do vault-init\n%s\tgrupo\t%s\n' "$Q1" "$Q2" "$Q1" | run merge --cwd "$CWD9" >/dev/null 2>"$T/g1e"; rc=$?
[ "$rc" = 0 ] && grep -q '^- assunto: Rodar o token do vault-init$' "$L9" && grep -q "^- grupo: $Q1\$" "$L9" && ok "assunto e grupo são gravados pelo merge" || bad "assunto/grupo (rc=$rc: $(cat "$T/g1e"))"
run read --cwd "$CWD9" | awk -F'\t' 'NF==5' | wc -l | tr -d ' ' | grep -qx 4 && ok "read não muda de formato: 5 colunas por item" || bad "read mudou de formato"
OUT="$(run grupo --cwd "$CWD9" --id "$Q1")"
[ "$(printf '%s\n' "$OUT" | wc -l | tr -d ' ')" = 2 ] && [ "$(printf '%s\n' "$OUT" | sed -n 1p | cut -f1-4)" = "$(printf '%s\tcabeça\tpromovido\tRodar o token do vault-init' "$Q1")" ] && [ "$(printf '%s\n' "$OUT" | sed -n 2p | cut -f1,2)" = "$(printf '%s\tmembro' "$Q2")" ] && ok "grupo --id da cabeça: cabeça primeiro, depois os membros" || bad "grupo da cabeça: $OUT"
[ "$(run grupo --cwd "$CWD9" --id "$Q2")" = "$OUT" ] && ok "grupo --id de um membro devolve o mesmo grupo" || bad "grupo de um membro"
[ "$(printf '%s\n' "$OUT" | sed -n 1p | awk -F'\t' '{print NF}')" = 6 ] && printf '%s\n' "$OUT" | sed -n 1p | cut -f6 | grep -q '^q1 (2026-07-01)' && ok "grupo: seis colunas, a última é a origem" || bad "colunas do grupo"
[ "$(run grupo --cwd "$CWD9" --id "$Q4")" = "$(printf '%s\tcabeça\tpor-triar\t—\t—\t' "$Q4")$(run grupo --cwd "$CWD9" --id "$Q4" | cut -f6)" ] && ok "um item sem grupo é o seu próprio grupo, com — nos campos vazios" || bad "item solitário"
run grupo --cwd "$CWD9" --id p-000000 >/dev/null 2>&1; [ $? = 2 ] && ok "grupo de um id que não existe: exit 2" || bad "grupo de id inexistente"
run grupo --cwd "$CWD9" >/dev/null 2>&1; [ $? = 2 ] && ok "grupo sem --id: exit 2" || bad "grupo sem --id"
run read --cwd "$CWD9" --id "$Q1" >/dev/null 2>&1; [ $? = 2 ] && ok "--id fora do subcomando grupo: exit 2" || bad "--id solto"
# Recusas do grupo: nada escrito
cp "$L9" "$T/g.pre"
for caso in "$Q4	grupo	p-000000" "$Q4	grupo	$Q4" "$Q4	grupo	$Q2" "$Q4	grupo	não-é-id"; do
  printf '%s\n' "$caso" | run merge --cwd "$CWD9" >/dev/null 2>&1; rc=$?
  [ "$rc" = 2 ] && cmp -s "$L9" "$T/g.pre" && ok "grupo recusado ($(printf '%s' "$caso" | cut -f3 | cut -c1-12)): exit 2, nada escrito" || bad "grupo aceite: $caso (rc=$rc)"
done
printf '%s\tgrupo\t%s\n' "$Q1" "$Q4" | run merge --cwd "$CWD9" >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] && cmp -s "$L9" "$T/g.pre" && ok "uma cabeça com membros não pode passar a membro: sem cadeias" || bad "cadeia aceite (rc=$rc)"
printf '%s\tgrupo\t\n' "$Q2" | run merge --cwd "$CWD9" >/dev/null 2>&1
! grep -q "^- grupo: " "$L9" && ok "grupo vazio tira o item do grupo (a linha desaparece)" || bad "grupo não removido"
[ "$(awk '/^### /{p=1} p' "$L9" | grep -c '^> ')" = 4 ] && ok "os 4 blocos citados continuam lá" || bad "blocos citados alterados"
run grupo --cwd "$T/sem-ledger" --id "$Q1" >/dev/null 2>&1; [ $? = 1 ] && ok "grupo sem ledger: exit 1" || bad "grupo sem ledger"

# Revisão: reabertura a partir de caducado e por-triar, linha em branco escrita à mão, tabulação no grupo
CWD10="$T/promo2"; mkdir -p "$CWD10"
printf 'r1\t2026-07-01\tuser\t%s\nr2\t2026-07-02\tuser\t%s\nr3\t2026-07-03\tuser\t%s\n' "$(b64 "Falta decidir R1")" "$(b64 "Falta decidir R2")" "$(b64 "Falta decidir R3")" | run append --cwd "$CWD10" >/dev/null
L10="$(run path --cwd "$CWD10")"
R1="$(grep '^### p-' "$L10" | sed -n 1p | cut -c5-12)"; R2="$(grep '^### p-' "$L10" | sed -n 2p | cut -c5-12)"; R3="$(grep '^### p-' "$L10" | sed -n 3p | cut -c5-12)"
py_insere() {  # py_insere <id> <linha de texto exacta> — insere depois da linha de metadados do item
  python3 -I - "$L10" "$1" "$2" <<'PY'
import sys
p, id_, linha = sys.argv[1:4]
L = open(p, encoding="utf-8").read().split("\n")
i = next(n for n, l in enumerate(L) if l.startswith("### " + id_ + " "))
k = next(n for n in range(i, len(L)) if L[n].startswith("- estado: "))
L.insert(k + 1, linha)
open(p, "w", encoding="utf-8").write("\n".join(L))
PY
}
sed -i.bak "/^### $R1 /,/^- bloco:/ s/^- estado: por-triar/- estado: caducado/" "$L10"; rm -f "$L10.bak"; py_insere "$R1" "- prazo: 2026-07-09"; py_insere "$R1" "- destino: BACKLOG.md · B1"
printf '%s\testado\taberto\n' "$R1" | run merge --cwd "$CWD10" >/dev/null
sed -n "/^### $R1 /,/^- bloco:/p" "$L10" | grep -q '^- destino-anterior: BACKLOG.md · B1$' && ! sed -n "/^### $R1 /,/^- bloco:/p" "$L10" | grep -q '^- destino: ' && ok "caducado -> aberto: o destino passa a destino-anterior" || bad "caducado -> aberto não moveu o destino"
! sed -n "/^### $R1 /,/^- bloco:/p" "$L10" | grep -q '^- reaberto:' && ok "caducado -> aberto: continua sem '- reaberto:' (comportamento da fase 3)" || bad "reaberto acrescentado a partir de caducado"
printf '%s\testado\tpromovido\n' "$R1" | run merge --cwd "$CWD10" >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] && ok "promovido depois de caducado -> aberto: o destino anterior não satisfaz a guarda" || bad "guarda satisfeita por destino-anterior (rc=$rc)"
py_insere "$R2" "- destino: BACKLOG.md · B2"
printf '%s\testado\taberto\n' "$R2" | run merge --cwd "$CWD10" >/dev/null
sed -n "/^### $R2 /,/^- bloco:/p" "$L10" | grep -q '^- destino-anterior: BACKLOG.md · B2$' && ok "por-triar -> aberto: o destino passa a destino-anterior" || bad "por-triar -> aberto não moveu o destino"
# linha `- destino: ` em branco escrita à mão não satisfaz a guarda (o `tem` faz strip)
py_insere "$R3" "- destino:    "
printf '%s\testado\tpromovido\n' "$R3" | run merge --cwd "$CWD10" >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] && ok "promovido com '- destino:' só com espaços no item: recusado" || bad "destino em branco satisfez a guarda (rc=$rc)"
# tabulação escrita à mão no assunto não parte as 6 colunas do grupo
python3 -I - "$L10" "$R3" <<'PY'
import sys
p, id_ = sys.argv[1:3]
L = open(p, encoding="utf-8").read().split("\n")
i = next(n for n, l in enumerate(L) if l.startswith("### " + id_ + " "))
k = next(n for n in range(i, len(L)) if L[n].startswith("- estado: "))
L.insert(k + 1, "- assunto: a\tb")
open(p, "w", encoding="utf-8").write("\n".join(L))
PY
[ "$(run grupo --cwd "$CWD10" --id "$R3" | awk -F'\t' '{print NF}')" = 6 ] && run grupo --cwd "$CWD10" --id "$R3" | cut -f4 | grep -qx 'a b' && ok "grupo: tabulação no assunto vira espaço, continuam 6 colunas" || bad "tabulação partiu as colunas do grupo"

# razão-anterior: descartado -> aberto (com reaberto) e por-triar -> aberto (sem reaberto) movem a razão
CWD11="$T/razao"; mkdir -p "$CWD11"
printf 'z1\t2026-07-01\tuser\t%s\nz2\t2026-07-02\tuser\t%s\n' "$(b64 "Falta decidir Z1")" "$(b64 "Falta decidir Z2")" | run append --cwd "$CWD11" >/dev/null
L11="$(run path --cwd "$CWD11")"
Z1="$(grep '^### p-' "$L11" | sed -n 1p | cut -c5-12)"; Z2="$(grep '^### p-' "$L11" | sed -n 2p | cut -c5-12)"
printf '%s\testado\tdescartado\n%s\trazão\tfora do âmbito\n' "$Z1" "$Z1" | run merge --cwd "$CWD11" >/dev/null
printf '%s\testado\taberto\n' "$Z1" | run merge --cwd "$CWD11" >/dev/null
sed -n "/^### $Z1 /,/^- bloco:/p" "$L11" | grep -q '^- razão-anterior: fora do âmbito$' && ! sed -n "/^### $Z1 /,/^- bloco:/p" "$L11" | grep -q '^- razão: ' && sed -n "/^### $Z1 /,/^- bloco:/p" "$L11" | grep -q "^- reaberto: $(date +%F)\$" && ok "descartado -> aberto: a razão passa a razão-anterior e '- razão:' desaparece" || bad "descartado -> aberto não moveu a razão"
python3 -I - "$L11" "$Z2" <<'PY2'
import sys
p, id_ = sys.argv[1:3]
L = open(p, encoding="utf-8").read().split("\n")
i = next(n for n, l in enumerate(L) if l.startswith("### " + id_ + " "))
k = next(n for n in range(i, len(L)) if L[n].startswith("- estado: "))
L.insert(k + 1, "- razão: triada à mão")
open(p, "w", encoding="utf-8").write("\n".join(L))
PY2
printf '%s\testado\taberto\n' "$Z2" | run merge --cwd "$CWD11" >/dev/null
sed -n "/^### $Z2 /,/^- bloco:/p" "$L11" | grep -q '^- razão-anterior: triada à mão$' && ! sed -n "/^### $Z2 /,/^- bloco:/p" "$L11" | grep -q '^- razão: ' && ! sed -n "/^### $Z2 /,/^- bloco:/p" "$L11" | grep -q '^- reaberto:' && ok "por-triar -> aberto: a razão passa a razão-anterior, sem reaberto" || bad "por-triar -> aberto não moveu a razão"

# Escrita concorrente: dois processos ao mesmo tempo nunca perdem itens (o defeito real era perda silenciosa
# com os dois a reportar sucesso, não duplicados). Total no ficheiro = itens iniciais + soma do que cada append reportou.
tsv_n() { local pre="$1" i; for i in 1 2 3 4 5 6 7 8 9 10; do printf '%s%s\t2026-11-01\tuser\t%s\n' "$pre" "$i" "$(b64 "Falta decidir $pre item $i")"; done; }
nitens() { run read --cwd "$1" 2>/dev/null | wc -l | tr -d ' '; }
# O append concorrente perde itens em qualquer formato do ledger: lê-o para saber que ids já lá estão e só depois anexa.
# Cada corrida parte, ainda assim, de um ledger de formato antigo (frase antiga no cabeçalho): exercita também a
# reescrita total do cabeçalho com os.replace, o caminho em que se perde um ficheiro inteiro em vez de alguns itens.
semeia_antigo() {
  printf 'c0\t2026-10-01\tuser\t%s\n' "$(b64 "Falta decidir o item semente")" | run append --cwd "$1" >/dev/null
  python3 -I - "$(run path --cwd "$1")" <<'PY'
import sys
p = sys.argv[1]
t = open(p, encoding="utf-8").read()
nova = "> Apagar um bloco não o recupera: a varredura incremental já viu essa sessão. Para forçar nova varredura, apaga o bloco `<!-- estado-varredura -->` no fim do ficheiro."
velha = "> Apagar um bloco faz o item voltar na corrida seguinte, como novo: o ledger é a memória."
assert nova in t
open(p, "w", encoding="utf-8").write(t.replace(nova, velha))
PY
}
perdidos=0; rodadas=8; falhou_rc=0; dupl=0; malf=0
for r in $(seq 1 $rodadas); do
  CWD12="$T/conc$r"; mkdir -p "$CWD12"; semeia_antigo "$CWD12"; L12="$(run path --cwd "$CWD12")"
  ( tsv_n "a$r-" | run append --cwd "$CWD12" > "$T/ra" 2>/dev/null; echo $? > "$T/ra.rc" ) &
  ( tsv_n "b$r-" | run append --cwd "$CWD12" > "$T/rb" 2>/dev/null; echo $? > "$T/rb.rc" ) &
  wait
  [ "$(cat "$T/ra.rc")$(cat "$T/rb.rc")" = 00 ] || falhou_rc=$((falhou_rc+1))
  esperado=$((1 + $(cat "$T/ra") + $(cat "$T/rb")))
  perdidos=$((perdidos + esperado - $(nitens "$CWD12")))
  dupl=$((dupl + $(grep -c '^### p-' "$L12") - $(grep '^### p-' "$L12" | cut -c5-12 | sort -u | wc -l | tr -d ' ')))
  malf=$((malf + $(run read --cwd "$CWD12" 2>&1 >/dev/null | wc -l | tr -d ' ')))
done
echo "  (corridas de append paralelo: $rodadas, itens perdidos: $perdidos, duplicados: $dupl, avisos de item malformado: $malf)"
[ "$falhou_rc" = 0 ] && [ "$perdidos" = 0 ] && ok "append paralelo: nenhum item perdido em $rodadas corridas (total = 1 + soma do reportado)" || bad "append paralelo: $perdidos itens perdidos em $rodadas corridas, $falhou_rc com rc != 0"
# Nota: esta asserção é estruturalmente incapaz de falhar (ids derivados de hash do conteúdo, mais exclusão mútua pelo
# trinco). Está aqui por rastrear o que o brief pedia («sem duplicados»), não como cobertura: a que conta é a dos perdidos.
[ "$dupl" = 0 ] && ok "append paralelo: sem ids duplicados" || bad "append paralelo: $dupl duplicados"
[ "$malf" = 0 ] && ok "append paralelo: ficheiro lido sem itens malformados" || bad "append paralelo: $malf avisos de item malformado"
[ ! -e "$L12.trinco" ] && ok "append paralelo: trinco removido no fim" || bad "append paralelo: trinco ficou"
# Mutante do trinco: o mesmo script com o `pede_trinco` desligado perde itens na mesma corrida. Sem isto a asserção «nenhum item
# perdido» acima só provava alguma coisa por uma medição que vive fora do git (e é probabilística: o mutante tem de perder).
MUTT="$T/mut-trinco"; mkdir -p "$MUTT"; cp "$HERE/../lib/pendentes-scan.sh" "$MUTT/"
python3 -I - "$SCRIPT" "$MUTT/pendentes-ledger.sh" <<'PY'
import sys
s = open(sys.argv[1], encoding="utf-8").read()
velho = '  mkdir -p "$(dirname "$LEDGER")"; pede_trinco\n'
assert velho in s
open(sys.argv[2], "w", encoding="utf-8").write(s.replace(velho, '  mkdir -p "$(dirname "$LEDGER")"\n'))
PY
perdidos_mut=0
for r in 1 2 3 4 5 6 7 8; do
  CWDM="$T/mutc$r"; mkdir -p "$CWDM"; semeia_antigo "$CWDM"
  ( tsv_n "a$r-" | "$BASH" "$MUTT/pendentes-ledger.sh" append --cwd "$CWDM" > "$T/ma" 2>/dev/null ) &
  ( tsv_n "b$r-" | "$BASH" "$MUTT/pendentes-ledger.sh" append --cwd "$CWDM" > "$T/mb" 2>/dev/null ) &
  wait
  perdidos_mut=$((perdidos_mut + 1 + $(cat "$T/ma") + $(cat "$T/mb") - $(nitens "$CWDM")))
done
echo "  (mutante sem trinco: itens perdidos em 8 corridas: $perdidos_mut)"
[ "$perdidos_mut" -gt 0 ] && ok "mutante sem o pede_trinco perde itens: a asserção «nenhum item perdido» depende do trinco" || bad "o mutante sem trinco não perdeu nada: a asserção não prova o trinco"

# append contra merge e state --write (que reescrevem o ficheiro inteiro com os.replace)
CWD12="$T/conc1"; L12="$(run path --cwd "$CWD12")"
SEED="$(run read --cwd "$CWD12" | head -1 | cut -f1)"
perdidos=0; falhou_rc=0
for r in $(seq 1 8); do
  antes="$(nitens "$CWD12")"; rm -f "$T/ra.rc"
  ( tsv_n "m$r-" | run append --cwd "$CWD12" > "$T/ra" 2>/dev/null; echo $? > "$T/ra.rc" ) &
  # Cada trabalhador faz pelo menos uma volta e escreve sempre o seu Sw: o conjunto final S1 S2 S3 não depende de a corrida
  # do append durar mais ou menos (antes dependia, e a asserção do bloco de estado era instável sob carga).
  for w in 1 2 3; do
    ( q=0; while :; do q=$((q+1)); printf '%s\tporquê\trodada %s-%s-%s\n' "$SEED" "$r" "$w" "$q" | run merge --cwd "$CWD12" >/dev/null 2>&1; printf 'S%s\t%s\t10\tab\tcd\n' "$w" "$q" | run state --cwd "$CWD12" --write >/dev/null 2>&1; [ ! -e "$T/ra.rc" ] && [ "$q" -lt 12 ] || break; done ) &
  done
  wait
  [ "$(cat "$T/ra.rc")" = 0 ] || falhou_rc=$((falhou_rc+1))
  perdidos=$((perdidos + antes + $(cat "$T/ra") - $(nitens "$CWD12")))
done
echo "  (append contra merge/state --write: itens perdidos: $perdidos)"
[ "$falhou_rc" = 0 ] && [ "$perdidos" = 0 ] && ok "append contra merge e state --write: nenhum item perdido" || bad "append contra merge/state: $perdidos perdidos, $falhou_rc rc != 0"
[ "$(run state --cwd "$CWD12" | cut -f1 | sort | tr '\n' ' ')" = "S1 S2 S3 " ] && ok "state --write concorrente: bloco de estado inteiro" || bad "state --write concorrente: bloco de estado partido"
[ ! -e "$L12.trinco" ] && ok "merge/state: trinco removido no fim" || bad "merge/state: trinco ficou"

# Trinco ocupado por um processo vivo: desistir é exit 4, stdout vazio, uma linha em stderr; o trinco alheio fica
sleep 30 & DONO=$!
mkdir "$L12.trinco"; printf '%s\n' "$DONO" > "$L12.trinco/pid"
antes="$(cksum < "$L12")"; INO="$(ls -di "$L12.trinco" | cut -d" " -f1)"
out="$(tsv_n "x-" | PRUMO_PENDENTES_TRINCO_ESPERA=1 run append --cwd "$CWD12" 2>"$T/err")"; rc=$?
[ "$rc" = 4 ] && [ -z "$out" ] && [ "$(wc -l < "$T/err" | tr -d ' ')" = 1 ] && grep -q 'trinco' "$T/err" && ok "trinco ocupado: append sai 4, stdout vazio, uma linha em stderr" || bad "trinco ocupado: rc=$rc out='$out'"
printf '%s\tporquê\tx\n' "$SEED" | PRUMO_PENDENTES_TRINCO_ESPERA=1 run merge --cwd "$CWD12" >/dev/null 2>&1; rc=$?
[ "$rc" = 4 ] && ok "trinco ocupado: merge sai 4" || bad "trinco ocupado: merge rc=$rc"
printf 'S9\t1\t10\tab\tcd\n' | PRUMO_PENDENTES_TRINCO_ESPERA=1 run state --cwd "$CWD12" --write >/dev/null 2>&1; rc=$?
[ "$rc" = 4 ] && ok "trinco ocupado: state --write sai 4" || bad "trinco ocupado: state --write rc=$rc"
run read --cwd "$CWD12" >/dev/null 2>&1; rc=$?
[ "$rc" = 0 ] && ok "trinco ocupado: read não precisa do trinco" || bad "trinco ocupado: read rc=$rc"
[ "$antes" = "$(cksum < "$L12")" ] && [ -d "$L12.trinco" ] && [ "$(cat "$L12.trinco/pid")" = "$DONO" ] && ok "quem desiste não toca no ledger nem remove o trinco alheio" || bad "quem desiste mexeu no ledger ou no trinco alheio"
[ "$(ls -di "$L12.trinco" | cut -d" " -f1)" = "$INO" ] && [ -z "$(ls -d "$L12".trinco.velho.* 2>/dev/null)" ] && ok "trinco com dono vivo: respeitado sem ser movido (nem rasto de .velho)" || bad "trinco com dono vivo foi movido"
# Dono vivo mas trinco com mais de 10 minutos (pid reutilizado por um processo alheio): quebra-se, a captura não pára
touch -t 202001010000 "$L12.trinco"
n="$(tsv_n "u-" | PRUMO_PENDENTES_TRINCO_ESPERA=5 run append --cwd "$CWD12" 2>/dev/null)"; rc=$?
[ "$rc" = 0 ] && [ "$n" = 10 ] && [ ! -e "$L12.trinco" ] && ok "trinco com pid vivo mas velho (pid reutilizado): quebrado, append faz-se" || bad "trinco velho com pid vivo: rc=$rc n='$n'"
kill "$DONO" 2>/dev/null; wait "$DONO" 2>/dev/null
# Sobras .velho.* de um processo que morreu a meio da quebra: limpas quando se toma o trinco
mkdir -p "$L12.trinco.velho.99999/x"
n="$(tsv_n "o-" | run append --cwd "$CWD12" 2>/dev/null)"
[ "$n" = 10 ] && [ -z "$(ls -d "$L12".trinco.velho.* 2>/dev/null)" ] && ok "sobras .velho.* órfãs limpas ao tomar o trinco" || bad "sobras .velho.* ficaram"
# Posse: se o trinco passou a ser de outro processo durante o append, não é apagado por nós à saída
sleep 30 & OUTRO=$!
tsv_n "k-" | "$BASH" "$SCRIPT" append --cwd "$CWD12" >/dev/null 2>&1 & ALVO=$!
for _ in $(seq 1 100); do [ "$(cat "$L12.trinco/pid" 2>/dev/null)" = "$ALVO" ] && break; sleep 0.02; done
# Corrida do lado do teste: se o append acabar entre a leitura do pid e o printf, o trinco já não existe e a asserção
# dá um falso `bad`, nunca um falso `ok`. Aceite: a instabilidade só pode ser na direcção segura.
printf '%s\n' "$OUTRO" > "$L12.trinco/pid"
wait "$ALVO" 2>/dev/null
[ "$(cat "$L12.trinco/pid" 2>/dev/null)" = "$OUTRO" ] && ok "trinco que já não é nosso: não é apagado à saída" || bad "apagámos um trinco alheio à saída"
kill "$OUTRO" 2>/dev/null; wait "$OUTRO" 2>/dev/null; rm -rf "$L12.trinco"

# Trinco sem dono (o processo morreu com ele na mão): é recuperado, não é eterno
sleep 0 & MORTO=$!; wait "$MORTO"
mkdir "$L12.trinco"
printf '%s\n' "$MORTO" > "$L12.trinco/pid"
n="$(tsv_n "y-" | PRUMO_PENDENTES_TRINCO_ESPERA=5 run append --cwd "$CWD12" 2>/dev/null)"; rc=$?
[ "$rc" = 0 ] && [ "$n" = 10 ] && [ ! -e "$L12.trinco" ] && ok "trinco de processo morto: recuperado, append faz-se e o trinco desaparece" || bad "trinco de processo morto: rc=$rc n='$n'"
mkdir "$L12.trinco"; touch -t 202001010000 "$L12.trinco"
n="$(tsv_n "w-" | PRUMO_PENDENTES_TRINCO_ESPERA=5 run append --cwd "$CWD12" 2>/dev/null)"; rc=$?
[ "$rc" = 0 ] && [ "$n" = 10 ] && ok "trinco sem pid e já velho: recuperado" || bad "trinco sem pid: rc=$rc n='$n'"
mkdir "$L12.trinco"
n="$(tsv_n "v-" | PRUMO_PENDENTES_TRINCO_ESPERA=1 run append --cwd "$CWD12" 2>/dev/null)"; rc=$?
[ "$rc" = 4 ] && [ -z "$n" ] && ok "trinco sem pid mas recente (dono a meio de o criar): respeitado" || bad "trinco sem pid recente: rc=$rc n='$n'"
rmdir "$L12.trinco"

# O trinco é libertado também nas recusas e nos erros
printf 'q1\t2026-11-02\tuser\t%s\nq2\t2026-11-02\tuser\n' "$(b64 "Falta decidir recusa")" | run append --cwd "$CWD12" >/dev/null 2>&1; rc=$?
[ "$rc" = 1 ] && [ ! -e "$L12.trinco" ] && ok "append com linha recusada (exit 1): trinco libertado" || bad "append recusado: rc=$rc, trinco=$([ -e "$L12.trinco" ] && echo ficou)"
printf 'p-ffffff\testado\taberto\n' | run merge --cwd "$CWD12" >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] && [ ! -e "$L12.trinco" ] && ok "merge recusado (exit 2): trinco libertado" || bad "merge recusado: rc=$rc, trinco=$([ -e "$L12.trinco" ] && echo ficou)"
printf 'lixo\n' | run state --cwd "$CWD12" --write >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] && [ ! -e "$L12.trinco" ] && ok "state --write recusado (exit 2): trinco libertado" || bad "state recusado: rc=$rc, trinco=$([ -e "$L12.trinco" ] && echo ficou)"
printf 'p-ffffff\testado\taberto\n' | run merge --cwd "$T/sem-ledger" >/dev/null 2>&1; rc=$?
[ "$rc" = 1 ] && [ ! -e "$(run path --cwd "$T/sem-ledger").trinco" ] && ok "merge sem ledger (exit 1): sem trinco" || bad "merge sem ledger: rc=$rc"
# O trinco toma-se antes de decidir «há ledger?»: sem ledger mas com o trinco ocupado, quem escreve espera/desiste (4) em vez de
# reescrever sem exclusão (se o ledger aparecer entre a verificação e a escrita, um append concorrente perderia-se por inteiro)
SL="$(run path --cwd "$T/sem-ledger").trinco"; sleep 30 & DONO2=$!; mkdir -p "$SL"; printf '%s\n' "$DONO2" > "$SL/pid"
printf 'S1\t1\t10\tab\tcd\n' | PRUMO_PENDENTES_TRINCO_ESPERA=1 run state --cwd "$T/sem-ledger" --write >/dev/null 2>&1; rc=$?
[ "$rc" = 4 ] && ok "state --write sem ledger com o trinco ocupado: espera pelo trinco (exit 4), não passa à frente" || bad "state --write sem ledger e trinco ocupado: rc=$rc"
kill "$DONO2" 2>/dev/null; wait "$DONO2" 2>/dev/null; rm -rf "$SL"
tsv_n "t-" | "$BASH" "$SCRIPT" append --cwd "$CWD12" >/dev/null 2>&1 & ALVO=$!
sleep 0.4; kill -TERM "$ALVO" 2>/dev/null; wait "$ALVO" 2>/dev/null
sleep 0.3
[ ! -e "$L12.trinco" ] && ok "append morto por SIGTERM: trinco libertado" || bad "append morto por SIGTERM deixou o trinco"
rm -rf "$L12.trinco"

# HOME real
[ "$(ls -la "$REAL_HOME/.prumo/pendentes" 2>&1)" = "$REAL_ANTES" ] && ok "read/merge: pasta de ledgers do HOME real intocada" || bad "HOME real alterado por merge"

# Argumentos
run bogus --cwd "$CWD" >/dev/null 2>&1; [ $? = 2 ] && ok "subcomando desconhecido: exit 2" || bad "subcomando"
run path >/dev/null 2>&1; [ $? = 2 ] && ok "sem --cwd: exit 2" || bad "sem --cwd"

echo "$PASS ok, $FAIL falhas"
[ "$FAIL" = 0 ]
