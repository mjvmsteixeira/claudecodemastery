#!/usr/bin/env bash
# Teste do bloco `# --- versionado` de references/promocao.md (a confirmação R38 do destino), extraído do próprio
# documento e corrido contra repositórios de teste: o que a skill manda correr é o que aqui se mede.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BASE="$(cd "$HERE/.." && pwd)"
DOC="$BASE/skills/prumo-pendentes/references/promocao.md"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
T="$(cd "$T" && pwd -P)"
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); echo "  ok   $1"; }
bad() { FAIL=$((FAIL+1)); echo "  FAIL $1"; }
export CLAUDE_PLUGIN_ROOT="$BASE"

awk '/^```bash$/ { getline l; if (l == "# --- versionado") { dentro=1; next } } dentro && /^```$/ { exit } dentro { print }' "$DOC" > "$T/bloco.sh"
[ -s "$T/bloco.sh" ] && ok "o bloco '# --- versionado' existe em promocao.md" || bad "bloco em falta"

estado() {  # estado <tipo> <alvo> <raiz> [cwd]
  ( cd "${4:-/}" && TIPO="$1" ALVO="$2" RAIZ="$3" bash -c '. "$0"; printf "%s" "$GIT_ESTADO"' "$T/bloco.sh" )
}

R="$T/repo"; mkdir -p "$R/docs/decisions" && cd "$R" || exit 1
git init -q; git config user.email t@t.t; git config user.name t
printf '# Backlog\n' > BACKLOG.md; printf '# Indice\n' > docs/decisions/README.md; echo x > solto.md; echo y > mod.md
git add BACKLOG.md docs mod.md; git commit -qm i
echo mais >> mod.md
cd "$T" || exit 1

[ "$(estado backlog "$R/BACKLOG.md" "$R")" = versionado ] && ok "ficheiro versionado e limpo: versionado" || bad "versionado: $(estado backlog "$R/BACKLOG.md" "$R")"
[ "$(estado backlog "$R/mod.md" "$R")" = modificado ] && ok "versionado com alterações por commitar: modificado" || bad "modificado: $(estado backlog "$R/mod.md" "$R")"
[ "$(estado backlog "$R/solto.md" "$R")" = nao-versionado ] && ok "ficheiro que existe e não está no git: nao-versionado" || bad "nao-versionado: $(estado backlog "$R/solto.md" "$R")"
[ "$(estado backlog "$R/nao-existe.md" "$R")" = nao-versionado ] && ok "ficheiro que não existe: nao-versionado" || bad "inexistente: $(estado backlog "$R/nao-existe.md" "$R")"
[ "$(estado decisoes "$R/docs/decisions" "$R")" = versionado ] && ok "decisoes: confirma o índice, não o directório" || bad "decisoes: $(estado decisoes "$R/docs/decisions" "$R")"
(cd "$R" && git rm -q --cached docs/decisions/README.md && git commit -qm sem-indice)
[ "$(estado decisoes "$R/docs/decisions" "$R")" = nao-versionado ] && ok "decisoes sem índice versionado: nao-versionado" || bad "decisoes sem índice: $(estado decisoes "$R/docs/decisions" "$R")"

N="$T/fora"; mkdir -p "$N"; echo z > "$N/BACKLOG.md"
[ "$(estado backlog "$N/BACKLOG.md" "$N")" = desconhecido ] && ok "fora de um repositório git: desconhecido, nunca versionado" || bad "fora do git: $(estado backlog "$N/BACKLOG.md" "$N")"
[ "$(estado backlog "$R/BACKLOG.md" "$T/nao-existe-raiz")" = desconhecido ] && ok "raiz que não existe: desconhecido" || bad "raiz inexistente"
[ "$(estado backlog "$R/BACKLOG.md" "$R" "$N")" = versionado ] && ok "chamado de outro directório: o cd à raiz decide, não o cwd" || bad "cwd manda: $(estado backlog "$R/BACKLOG.md" "$R" "$N")"

# A armadilha medida: outro repositório, com o mesmo nome de ficheiro versionado, como cwd do chamador
O="$T/outro"; mkdir -p "$O"; (cd "$O" && git init -q && git config user.email t@t.t && git config user.name t && echo o > solto.md && git add solto.md && git commit -qm o)
[ "$(estado backlog "$R/solto.md" "$R" "$O")" = nao-versionado ] && ok "cwd noutro repositório com um ficheiro do mesmo nome versionado: não herda o veredicto dele" || bad "armadilha do cwd: $(estado backlog "$R/solto.md" "$R" "$O")"
OUT="$(cd "$O" && bash "$BASE/lib/pendentes-predicate.sh" --meaning open-on-failure -- git ls-files --error-unmatch solto.md)"
[ "$OUT" = fechado ] && ok "o lançador corre o git no cwd do chamador (é por isso que o bloco faz cd)" || bad "premissa do cwd mudou: $OUT"

echo "$PASS ok, $FAIL falhas"
[ "$FAIL" = 0 ]
