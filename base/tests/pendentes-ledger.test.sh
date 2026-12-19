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
[ -e "$p1" ] || ok "path não cria ficheiros"
[ -d "$HOME/.prumo/pendentes" ] && ok "ledgers dentro do HOME de teste" || bad "HOME de teste"

# Bloco com cabeçalhos não parte a estrutura
L4="$(run path --cwd "$T/longo")"; [ "$(grep -c "^## " "$L4")" = 0 ] && ok "cabeçalho dentro do bloco fica em citação" || bad "estrutura"

# Argumentos
run bogus --cwd "$CWD" >/dev/null 2>&1; [ $? = 2 ] && ok "subcomando desconhecido: exit 2" || bad "subcomando"
run path >/dev/null 2>&1; [ $? = 2 ] && ok "sem --cwd: exit 2" || bad "sem --cwd"

echo "$PASS ok, $FAIL falhas"
[ "$FAIL" = 0 ]
