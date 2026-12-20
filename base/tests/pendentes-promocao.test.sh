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
  ( cd "${4:-/}" && TIPO="$1" ALVO="$2" RAIZ="$3" "$BASH" -c '. "$0"; printf "%s" "$GIT_ESTADO"' "${BLOCO:-$T/bloco.sh}" )
}

printf 'GIT_ESTADO="$BASH_VERSION"\n' > "$T/sonda.sh"
[ "$(BLOCO="$T/sonda.sh" estado backlog x /)" = "$BASH_VERSION" ] && ok "o bloco corre, via o mesmo estado(), no mesmo bash que a suite ($BASH_VERSION)" || bad "o estado() corre o bloco noutro bash que a suite"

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
[ "$(estado backlog "$N/BACKLOG.md" "$N")" = sem-git ] && ok "fora de um repositório git: sem-git (confirmado, não desconhecido)" || bad "fora do git: $(estado backlog "$N/BACKLOG.md" "$N")"
# O desconhecido continua a existir para o seu caso: o git existe e não respondeu (aqui, um git que falha com outra mensagem)
FG="$T/fakegit"; mkdir -p "$FG"; printf '#!/bin/sh\necho "fatal: detected dubious ownership in repository" >&2\nexit 128\n' > "$FG/git"; chmod +x "$FG/git"
[ "$(PATH="$FG:$PATH" estado backlog "$N/BACKLOG.md" "$N")" = desconhecido ] && ok "git que existe e falha com outra mensagem (fora de um repo): desconhecido, nunca sem-git" || bad "git que não respondeu: $(PATH="$FG:$PATH" estado backlog "$N/BACKLOG.md" "$N")"
printf '#!/bin/sh\nexit 127\n' > "$FG/git"
[ "$(PATH="$FG:$PATH" estado backlog "$N/BACKLOG.md" "$N")" = desconhecido ] && ok "git que sai com 127 sem mensagem: desconhecido" || bad "git mudo: $(PATH="$FG:$PATH" estado backlog "$N/BACKLOG.md" "$N")"
[ "$(estado backlog "$N/BACKLOG.md" "$T/fora-nao-existe")" = desconhecido ] && ok "sem-git não vaza para uma raiz que não existe: desconhecido" || bad "raiz inexistente a ler sem-git"
# o sem-git tem linha própria na tabela, e diz que pergunta em vez de parar
grep -q '^| `sem-git` | como `nao-versionado`: \*\*pergunta, não pára\*\*' "$DOC" && ok "promocao.md: a tabela trata sem-git como nao-versionado (pergunta, não pára)" || bad "tabela sem a linha sem-git"
grep -q '^| `desconhecido` | \*\*o passo pára' "$DOC" && ! grep -q 'fora de um repositório git, ou o git não respondeu' "$DOC" && ok "promocao.md: o desconhecido pára e já não diz que fora do git é desconhecido" || bad "frase do desconhecido"
[ "$(estado backlog "$R/BACKLOG.md" "$T/nao-existe-raiz")" = desconhecido ] && ok "raiz que não existe: desconhecido" || bad "raiz inexistente"
[ "$(estado backlog "$R/BACKLOG.md" "$R" "$N")" = versionado ] && ok "chamado de outro directório: o cd à raiz decide, não o cwd" || bad "cwd manda: $(estado backlog "$R/BACKLOG.md" "$R" "$N")"

# A armadilha medida: outro repositório, com o mesmo nome de ficheiro versionado, como cwd do chamador
O="$T/outro"; mkdir -p "$O"; (cd "$O" && git init -q && git config user.email t@t.t && git config user.name t && echo o > solto.md && git add solto.md && git commit -qm o)
[ "$(estado backlog "$R/solto.md" "$R" "$O")" = nao-versionado ] && ok "cwd noutro repositório com um ficheiro do mesmo nome versionado: não herda o veredicto dele" || bad "armadilha do cwd: $(estado backlog "$R/solto.md" "$R" "$O")"
OUT="$(cd "$O" && "$BASH" "$BASE/lib/pendentes-predicate.sh" --meaning open-on-failure -- git ls-files --error-unmatch solto.md)"
[ "$OUT" = fechado ] && ok "o lançador corre o git no cwd do chamador (é por isso que o bloco faz cd)" || bad "premissa do cwd mudou: $OUT"

# Os três braços que um bloco mutado deixava dizer «versionado» sobre o que não é
# (a) diff que não responde (repositório sem commits): ls-files diz que está no índice, o diff não decide
E="$T/semcommits"; mkdir -p "$E"; (cd "$E" && git init -q && echo a > a.md && git add a.md)
[ "$(estado backlog "$E/a.md" "$E")" = desconhecido ] && ok "no índice mas sem HEAD (o diff não responde): desconhecido, nunca versionado" || bad "braço *) do diff: $(estado backlog "$E/a.md" "$E")"
# (b) alteração já em staging: sem HEAD o `git diff --quiet` compara índice e árvore e dá limpo
(cd "$R" && echo mais >> BACKLOG.md && git add BACKLOG.md)
[ "$(estado backlog "$R/BACKLOG.md" "$R")" = modificado ] && ok "alteração em staging por commitar: modificado (o diff compara com HEAD)" || bad "diff sem HEAD: $(estado backlog "$R/BACKLOG.md" "$R")"
# (c) decisoes: o directório tem ficheiros versionados mas o índice não existe
D="$T/dec"; mkdir -p "$D/docs/decisions"; (cd "$D" && git init -q && git config user.email t@t.t && git config user.name t && echo d > docs/decisions/2026-01-01-x.md && git add docs && git commit -qm d)
[ "$(estado decisoes "$D/docs/decisions" "$D")" = nao-versionado ] && ok "decisoes com o directório versionado e sem índice: nao-versionado (confirma-se o índice)" || bad "decisoes sem /README.md: $(estado decisoes "$D/docs/decisions" "$D")"
# (d) declarado para o mesmo directório: o índice não está versionado mas outro ficheiro sim, confirma-se o índice
(cd "$D" && git rm -q --cached docs/decisions/README.md 2>/dev/null; echo i > docs/decisions/README.md; git add docs/decisions/2026-01-01-x.md)
[ "$(estado declarado "$D/docs/decisions" "$D")" = nao-versionado ] && ok "declarado para um directório de decisões, índice por versionar e outro ficheiro versionado: nao-versionado" || bad "declarado para directório: $(estado declarado "$D/docs/decisions" "$D")"
[ "$(estado backlog "$D/docs/decisions/2026-01-01-x.md" "$D")" = versionado ] && ok "um ficheiro (não directório) continua a confirmar-se a si próprio" || bad "ficheiro dentro do directório: $(estado backlog "$D/docs/decisions/2026-01-01-x.md" "$D")"

# O bloco `# --- marcar`: só os membros `aberto` de um grupo passam a promovido; o resolvido e o descartado mantêm o veredicto
awk '/^```bash$/ { getline l; if (l == "# --- marcar") { dentro=1; next } } dentro && /^```$/ { exit } dentro { print }' "$DOC" > "$T/marcar.sh"
[ -s "$T/marcar.sh" ] && ok "o bloco '# --- marcar' existe em promocao.md" || bad "bloco marcar em falta"
export HOME="$T/home"; mkdir -p "$HOME"; CW="$T/pj"; mkdir -p "$CW"
LG() { "$BASH" "$BASE/lib/pendentes-ledger.sh" "$@"; }
b64() { printf '%s' "$1" | base64 | tr -d '\n'; }
printf 'a\t2026-07-01\tuser\t%s\nb\t2026-07-02\tuser\t%s\nc\t2026-07-03\tuser\t%s\nd\t2026-07-04\tuser\t%s\n' "$(b64 "Falta decidir A")" "$(b64 "Falta decidir B")" "$(b64 "Falta decidir C")" "$(b64 "Falta decidir D")" | LG append --cwd "$CW" >/dev/null
set -- $(LG read --cwd "$CW" | cut -f1); IA=$1; IB=$2; IC=$3; ID_=$4
printf '%s\testado\taberto\n%s\tassunto\tAssunto de teste\n%s\testado\tresolvido\n%s\tprova\tteste verde\n%s\testado\tdescartado\n%s\trazão\tfora do âmbito\n%s\testado\taberto\n' "$IA" "$IA" "$IB" "$IB" "$IC" "$IC" "$ID_" | LG merge --cwd "$CW" >/dev/null
printf '%s\tgrupo\t%s\n%s\tgrupo\t%s\n%s\tgrupo\t%s\n' "$IB" "$IA" "$IC" "$IA" "$ID_" "$IA" | LG merge --cwd "$CW" >/dev/null
sed -e "s/^ID_ASSUNTO=.*/ID_ASSUNTO=\"$IC\"/" -e 's/^DESTINO=.*/DESTINO="BACKLOG.md · B1"/' "$T/marcar.sh" > "$T/marcar2.sh"
CWD="$CW" "$BASH" "$T/marcar2.sh" >/dev/null 2>&1
est() { LG read --cwd "$CW" | awk -F'\t' -v i="$1" '$1==i{print $2}'; }
[ "$(est "$IA")" = promovido ] && [ "$(est "$ID_")" = promovido ] && ok "marcar: a cabeça e o membro aberto passam a promovido" || bad "marcar: $(est "$IA") $(est "$ID_")"
[ "$(est "$IB")" = resolvido ] && [ "$(est "$IC")" = descartado ] && ok "marcar: o membro resolvido e o descartado mantêm o veredicto" || bad "marcar apagou veredictos: $(est "$IB") $(est "$IC")"
LGF="$(LG path --cwd "$CW")"
[ "$(grep -c '^- destino: BACKLOG.md · B1$' "$LGF")" = 2 ] && grep -q '^- prova: teste verde$' "$LGF" && grep -q '^- razão: fora do âmbito$' "$LGF" && ok "marcar: destino só nos dois promovidos; prova e razão intactas" || bad "destino/prova/razão: $(grep -c '^- destino:' "$LGF")"

# O número do merge é lido: um grupo que falha (id inexistente) não pode acabar em sucesso silencioso
cp "$LGF" "$T/antes-falha"
sed -e 's/^ID_ASSUNTO=.*/ID_ASSUNTO="p-ffffff"/' -e 's/^DESTINO=.*/DESTINO="BACKLOG.md · B9"/' "$T/marcar.sh" > "$T/marcar3.sh"
SAI="$(CWD="$CW" "$BASH" "$T/marcar3.sh" 2>"$T/err3")"; rc=$?
[ "$rc" != 0 ] && grep -q 'o grupo falhou' "$T/err3" && ! grep -q 'nenhum membro aberto' "$T/err3" && [ "$SAI" != 0 ] && cmp -s "$LGF" "$T/antes-falha" && ok "marcar: grupo com id inexistente pára com exit != 0 e mensagem, sem '0' de sucesso (rc=$rc)" || bad "marcar com grupo falhado: rc=$rc saída='$SAI'"
# Um grupo sem nenhum membro aberto também pára (já tudo promovido pela corrida anterior)
CWD="$CW" "$BASH" "$T/marcar2.sh" >/dev/null 2>"$T/err4"; rc=$?
[ "$rc" != 0 ] && grep -q 'nenhum membro aberto' "$T/err4" && ! grep -q 'o grupo falhou' "$T/err4" && cmp -s "$LGF" "$T/antes-falha" && ok "marcar: grupo sem membros abertos pára com mensagem em vez de marcar 0" || bad "marcar sem abertos: rc=$rc"
# Caminho feliz: imprime o número que o merge confirmou
printf 'e\t2026-07-05\tuser\t%s\n' "$(b64 "Falta decidir E")" | LG append --cwd "$CW" >/dev/null
IE="$(LG read --cwd "$CW" | cut -f1 | tail -1)"; printf '%s\testado\taberto\n' "$IE" | LG merge --cwd "$CW" >/dev/null
sed -e "s/^ID_ASSUNTO=.*/ID_ASSUNTO=\"$IE\"/" -e 's/^DESTINO=.*/DESTINO="BACKLOG.md · B2"/' "$T/marcar.sh" > "$T/marcar5.sh"
[ "$(CWD="$CW" "$BASH" "$T/marcar5.sh" 2>/dev/null)" = "marcados: 1" ] && [ "$(est "$IE")" = promovido ] && ok "marcar: um item aberto, o merge confirma 1 e o bloco di-lo" || bad "marcar feliz: $(est "$IE")"

# Stub do ledger: delega tudo no real excepto o merge, que consome o stdin e imprime/sai como mandado
SR="$T/stubroot"; mkdir -p "$SR/lib"
cat > "$SR/lib/pendentes-ledger.sh" <<STUB
#!/usr/bin/env bash
if [ "\$1" = merge ]; then cat >/dev/null; echo "\${STUB_N:-0}"; exit "\${STUB_RC:-0}"; fi
exec "$BASH" "$BASE/lib/pendentes-ledger.sh" "\$@"
STUB
printf 'f\t2026-07-06\tuser\t%s\ng\t2026-07-07\tuser\t%s\n' "$(b64 "Falta decidir F")" "$(b64 "Falta decidir G")" | LG append --cwd "$CW" >/dev/null
set -- $(LG read --cwd "$CW" | cut -f1 | tail -2); IF=$1; IG=$2
printf '%s\testado\taberto\n%s\testado\taberto\n%s\tgrupo\t%s\n' "$IF" "$IG" "$IG" "$IF" | LG merge --cwd "$CW" >/dev/null
sed -e "s/^ID_ASSUNTO=.*/ID_ASSUNTO=\"$IF\"/" -e 's/^DESTINO=.*/DESTINO="BACKLOG.md · B3"/' "$T/marcar.sh" > "$T/marcar6.sh"
cp "$LGF" "$T/antes-stub"
# divergência: 2 abertos, o merge diz 1
SAI="$(CLAUDE_PLUGIN_ROOT="$SR" STUB_N=1 CWD="$CW" "$BASH" "$T/marcar6.sh" 2>"$T/err6")"; rc=$?
[ "$rc" = 1 ] && grep -q 'o merge alterou 1 itens e eram esperados 2' "$T/err6" && ! grep -q '^marcados' <<<"$SAI" && ok "marcar: o número do merge diverge do contado: pára com rc=1 e a mensagem da divergência" || bad "divergência: rc=$rc err='$(cat "$T/err6")' saída='$SAI'"
# merge falhado: rc=3 com número certo na saída; a mensagem diz que o texto está escrito e o item aberto
SAI="$(CLAUDE_PLUGIN_ROOT="$SR" STUB_N=2 STUB_RC=3 CWD="$CW" "$BASH" "$T/marcar6.sh" 2>"$T/err7")"; rc=$?
[ "$rc" = 1 ] && grep -q 'o merge falhou: o texto está escrito e o item continua aberto' "$T/err7" && ! grep -q 'o merge alterou' "$T/err7" && ! grep -q '^marcados' <<<"$SAI" && cmp -s "$LGF" "$T/antes-stub" && ok "marcar: merge com rc=3 pára com a mensagem do texto já escrito (mesmo com o número certo)" || bad "merge falhado: rc=$rc err='$(cat "$T/err7")'"
# controlo: o stub com o número certo e rc=0 passa
SAI="$(CLAUDE_PLUGIN_ROOT="$SR" STUB_N=2 CWD="$CW" "$BASH" "$T/marcar6.sh" 2>/dev/null)"; rc=$?
[ "$rc" = 0 ] && [ "$SAI" = "marcados: 2" ] && ok "marcar: controlo do stub, número certo e rc=0: marcados: 2" || bad "controlo do stub: rc=$rc '$SAI'"

# Os passos 1 e 3 dizem o que fazer com o stderr e com a precedência que não serve
grep -q 'stderr vazio: ausência' "$DOC" && grep -q 'stderr com uma razão: recusa' "$DOC" && grep -q 'o script recusou o destino' "$DOC" && ok "promocao.md passo 1: distingue ausência (stderr vazio) de recusa (stderr com razão)" || bad "passo 1 sem a distinção ausência/recusa"
grep -q 'pendentes-destino.sh --cwd "\$CWD" --todos' "$DOC" && grep -q 'usar a fonte seguinte à do directório de decisões, qualquer que seja o tipo com que chegou' "$DOC" && grep -q 'Se a lista não tem outra linha, aí sim parar' "$DOC" && ok "promocao.md passo 3: decisões recusada, corre --todos e usa a fonte seguinte; sem seguinte, pára" || bad "passo 3 sem o escape --todos"

# Os resumos da promoção dizem o mesmo que a referência: só os `aberto`; e o allowed-tools não promete um pedido
CMD="$BASE/commands/prumo-pendentes.md"; SK="$BASE/skills/prumo-pendentes/SKILL.md"
! grep -rq 'todos os blocos do assunto' "$BASE/commands" "$BASE/skills" && grep -q 'blocos do assunto que estão `aberto`' "$CMD" && grep -q 'blocos do assunto que estão `aberto`' "$SK" && ok "command e SKILL marcam só os blocos abertos (nenhum «todos os blocos do assunto» no plugin)" || bad "resumo a mandar marcar todos os blocos"
! grep -rq 'por isso cada escrita por elas passa\|pede a permissão do Claude Code, além' "$CMD" "$SK" && grep -q 'concede, não restringe' "$CMD" && grep -q 'concede, não restringe' "$SK" && ! grep -rq 'única confirmação que existe sempre' "$CMD" "$SK" && grep -q 'regra da skill, não barreira do sistema: nada a obriga em `auto`' "$CMD" && grep -q 'regra da skill, não barreira do sistema: nada a obriga em `auto`' "$SK" && ok "command e SKILL nomeiam a condição do Edit/Write em vez de prometerem o pedido" || bad "promessa do pedido de permissão"

# O directório de decisões que chega por `declarado` (o caso deste repositório) também recebe a pergunta e o escape
grep -q 'qualquer outro cujo caminho seja um directório (um `declarado`' "$DOC" && ! grep -q 'linha seguinte à de `decisoes`' "$DOC" && ok "promocao.md passo 3: a pergunta vale para um directório de decisões chegado por declarado" || bad "passo 3 só cobre o tipo decisoes"

# As condições concretas em que Edit/Write não pedem nada, e sob que permissões, ficam nomeadas
for F in "$CMD" "$SK"; do
  if grep -q 'sob as permissões em vigor' "$F" && grep -Eq '`auto`, (em )?`acceptEdits`, (em )?bypass,? ou com uma regra `allow` para `Edit`' "$F"; then ok "$(basename "$F"): nomeia auto, acceptEdits, bypass e a regra allow, sob as permissões em vigor"
  else bad "condições concretas em falta em $F"; fi
done

# A versão do plugin.json é a da entrada mais recente do CHANGELOG
PV="$(sed -n 's/.*"version": *"\([^"]*\)".*/\1/p' "$BASE/.claude-plugin/plugin.json" | head -1)"
CV="$(sed -n 's/^## v\([0-9][0-9.]*\) .*/\1/p' "$BASE/CHANGELOG.md" | head -1)"
[ -n "$PV" ] && [ "$PV" = "$CV" ] && ok "plugin.json ($PV) coincide com a entrada mais recente do CHANGELOG" || bad "plugin.json '$PV' vs CHANGELOG '$CV'"

echo "$PASS ok, $FAIL falhas"
[ "$FAIL" = 0 ]
