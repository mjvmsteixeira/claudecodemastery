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
run() { bash "$SCRIPT" "$@"; }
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

# Argumentos
run bogus --cwd "$CWD" >/dev/null 2>&1; [ $? = 2 ] && ok "subcomando desconhecido: exit 2" || bad "subcomando"
run path >/dev/null 2>&1; [ $? = 2 ] && ok "sem --cwd: exit 2" || bad "sem --cwd"

echo "$PASS ok, $FAIL falhas"
[ "$FAIL" = 0 ]
