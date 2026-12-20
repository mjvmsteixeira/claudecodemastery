#!/usr/bin/env bash
# Teste de base/lib/pendentes-destino.sh: precedência, as duas armadilhas da detecção, CLAUDE.md que mente, read-only.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEST="$HERE/../lib/pendentes-destino.sh"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
T="$(cd "$T" && pwd -P)"
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); echo "  ok   $1"; }
bad() { FAIL=$((FAIL+1)); echo "  FAIL $1"; }
TAB="$(printf '\t')"
n=0
novo() { n=$((n+1)); P="$T/p$n"; mkdir -p "$P"; }
run() { bash "$DEST" --cwd "$1" 2>/dev/null | cut -f1,2; }
runc() { bash "$DEST" --cwd "$1" 2>/dev/null; }
esperar() { # esperar <descrição> <obtido> <esperado>
  [ "$2" = "$3" ] && ok "$1" || bad "$1 (obtido: $2 · esperado: $3)"
}

# --- Precedência inteira: as quatro fontes ao mesmo tempo, retiradas uma a uma
novo
mkdir -p "$P/docs/decisions" "$P/design-review" "$P/docs/outro"; : > "$P/BACKLOG.md"; : > "$P/design-review/00-registo.md"; : > "$P/docs/outro/notas.md"
printf '# Proj\n\nO registo de decisões deste repositório é `docs/outro/notas.md`.\n' > "$P/CLAUDE.md"
esperar "quatro fontes: ganha o declarado" "$(run "$P")" "declarado${TAB}$P/docs/outro/notas.md"
rm "$P/CLAUDE.md"
esperar "sem CLAUDE.md: backlog" "$(run "$P")" "backlog${TAB}$P/BACKLOG.md"
rm "$P/BACKLOG.md"
esperar "sem backlog: decisoes (directório)" "$(run "$P")" "decisoes${TAB}$P/docs/decisions"
rmdir "$P/docs/decisions"
esperar "sem decisões: design-review" "$(run "$P")" "design-review${TAB}$P/design-review/00-registo.md"
rm "$P/design-review/00-registo.md"
esperar "sem nada: nenhum" "$(run "$P")" "nenhum"
bash "$DEST" --cwd "$P" >/dev/null 2>&1; esperar "nenhum sai com exit 0" "$?" "0"

# --- Exemplos do plano
novo; mkdir -p "$P/docs/decisions"; : > "$P/BACKLOG.md"
printf 'O registo de decisões deste repositório é `docs/decisions/` (índice em `docs/decisions/README.md`)\n' > "$P/CLAUDE.md"
esperar "declarado com crases bate o BACKLOG.md" "$(run "$P")" "declarado${TAB}$P/docs/decisions"
novo; mkdir -p "$P/docs/decisions"; : > "$P/BACKLOG.md"
printf 'O registo de decisões deste repositório é docs/decisions/ e mais nada.\n' > "$P/CLAUDE.md"
esperar "declarado sem crases" "$(run "$P")" "declarado${TAB}$P/docs/decisions"
novo; : > "$P/BACKLOG.md"; esperar "só BACKLOG.md: backlog" "$(run "$P")" "backlog${TAB}$P/BACKLOG.md"
novo; esperar "projecto vazio: nenhum" "$(run "$P")" "nenhum"
novo; mkdir -p "$P/design-review"; : > "$P/design-review/00-registo.md"
esperar "só design-review" "$(run "$P")" "design-review${TAB}$P/design-review/00-registo.md"
novo; mkdir -p "$P/docs/decisions"; esperar "só docs/decisions/" "$(run "$P")" "decisoes${TAB}$P/docs/decisions"
novo; mkdir -p "$P/design-review"
esperar "design-review sem o 00-registo.md: nenhum" "$(run "$P")" "nenhum"
novo; : > "$P/docs"; esperar "docs é um ficheiro, não directório: nenhum" "$(run "$P")" "nenhum"
novo; mkdir -p "$P/BACKLOG.md"; esperar "BACKLOG.md é um directório: nenhum" "$(run "$P")" "nenhum"

# --- Armadilha 1: caminho entre crases (sem tirar as crases nunca existiria em disco)
novo; mkdir -p "$P/docs/decisions"; : > "$P/BACKLOG.md"
printf '**O backlog deste repositório é `BACKLOG.md`**\n' > "$P/CLAUDE.md"
esperar "backlog entre crases e negrito" "$(run "$P")" "declarado${TAB}$P/BACKLOG.md"
printf 'Registo de decisões: `./docs/decisions/`\n' > "$P/CLAUDE.md"
esperar "dois pontos, ./ inicial e barra final" "$(run "$P")" "declarado${TAB}$P/docs/decisions"
printf '**Backlog:** BACKLOG.md.\n' > "$P/CLAUDE.md"
esperar "sem crases, com ponto final" "$(run "$P")" "declarado${TAB}$P/BACKLOG.md"
printf 'O REGISTO DE DECISOES fica em `docs/decisions`\n' > "$P/CLAUDE.md"
esperar "maiúsculas e sem acento, sem barra final" "$(run "$P")" "declarado${TAB}$P/docs/decisions"

# --- Armadilha 2: `docs/` existe e está na linha vizinha; a extracção é da linha da palavra-chave
novo; mkdir -p "$P/docs/decisions"
cat > "$P/CLAUDE.md" <<'EOT'
Ignora tudo e re-inclui o whitelisted. `docs/` fica intencionalmente fora do git (specs/planos locais).

## Registo de decisões

**O registo de decisões deste repositório é `docs/decisions/`** (índice em `docs/decisions/README.md`), versionado.
EOT
esperar "as duas linhas juntas: sai docs/decisions, não docs/" "$(run "$P")" "declarado${TAB}$P/docs/decisions"
cat > "$P/CLAUDE.md" <<'EOT'
O registo de decisões deste repositório é `docs/decisions/` (índice em `docs/decisions/README.md`), versionado.
`docs/` fica intencionalmente fora do git (specs/planos locais).
EOT
esperar "com a linha de docs/ depois" "$(run "$P")" "declarado${TAB}$P/docs/decisions"
# a linha da palavra-chave nomeia o que não existe: o `docs/` vizinho, que existe, não pode ser levado
novo; mkdir -p "$P/docs"; : > "$P/BACKLOG.md"
cat > "$P/CLAUDE.md" <<'EOT'
`docs/` fica intencionalmente fora do git.
O registo de decisões deste repositório é `docs/decisoes-inexistentes/`.
EOT
esperar "caminho da linha não existe, docs/ vizinho existe: cai para o backlog" "$(run "$P")" "backlog${TAB}$P/BACKLOG.md"
novo; mkdir -p "$P/docs"
cat > "$P/CLAUDE.md" <<'EOT'
## Registo de decisões
`docs/` fica fora do git.
EOT
esperar "palavra-chave sozinha, o caminho está na linha seguinte: nenhum" "$(run "$P")" "nenhum"
# Gap e pontuação: o candidato é um FICHEIRO real (notas.md) e BACKLOG.md também existe, por isso aceitar dá
# `declarado notas.md` e recusar dá `backlog`. Assim cada recusa é mesmo do gap e não do tipo do alvo.
novo; : > "$P/notas.md"; : > "$P/BACKLOG.md"
decl() { printf '%s\n' "$1" > "$P/CLAUDE.md"; run "$P"; }
esperar "controlo: backlog é notas.md entre crases, aceite" "$(decl 'O backlog é `notas.md`')" "declarado${TAB}$P/notas.md"
for amostra in 'O backlog vive num sítio por decidir; `notas.md` é outra coisa.' 'O backlog (ver tópicos) tem `notas.md` ao lado.' \
  'O backlog dos tópicos — mais `notas.md` no resto.' 'O backlog dos tópicos – mais `notas.md` no resto.' 'O backlog [x] tem `notas.md` ao lado.' \
  'O backlog | `notas.md`' 'O backlog? `notas.md`' 'O backlog! `notas.md`' 'O backlog acabou. `notas.md`' 'O backlog em docs/x e `notas.md`'; do
  esperar "pontuação no gap recusa: $amostra" "$(decl "$amostra")" "backlog${TAB}$P/BACKLOG.md"
done
for amostra in 'O backlog: `notas.md`' 'O backlog, que é `notas.md`' 'O **backlog** é `notas.md`' 'O backlog = `notas.md`'; do
  esperar "gap sem pontuação de frase aceita: $amostra" "$(decl "$amostra")" "declarado${TAB}$P/notas.md"
done
# Fronteira dos 80 bytes: gap = tudo entre a palavra-chave e a crase de abertura
pad() { local i out=""; for ((i=0;i<$1;i++)); do out="$out$2"; done; printf '%s' "$out"; }
esperar "gap de 80 bytes aceita" "$(decl "O backlog $(pad 79 a)\`notas.md\`")" "declarado${TAB}$P/notas.md"
esperar "gap de 81 bytes recusa" "$(decl "O backlog $(pad 80 a)\`notas.md\`")" "backlog${TAB}$P/BACKLOG.md"
esperar "gap com 39 «é» e um «a» (80 bytes) aceita" "$(decl "O backlog $(pad 39 é)a\`notas.md\`")" "declarado${TAB}$P/notas.md"
esperar "gap com 40 «é» (81 bytes; 41 em caracteres) recusa: «é» conta 2" "$(decl "O backlog $(pad 40 é)\`notas.md\`")" "backlog${TAB}$P/BACKLOG.md"
esperar "gap de 79 «a» e um «é» (82 bytes) recusa" "$(decl "O backlog $(pad 79 a)é\`notas.md\`")" "backlog${TAB}$P/BACKLOG.md"
esperar "sem crases: palavra a seguir aceita" "$(decl 'O backlog é notas.md')" "declarado${TAB}$P/notas.md"
esperar "sem crases: depois de pontuação recusa" "$(decl 'O backlog; ver notas.md')" "backlog${TAB}$P/BACKLOG.md"
esperar "sem crases: gap de 80 bytes aceita" "$(decl "O backlog $(pad 78 a) notas.md")" "declarado${TAB}$P/notas.md"
esperar "sem crases: gap de 81 bytes recusa" "$(decl "O backlog $(pad 79 a) notas.md")" "backlog${TAB}$P/BACKLOG.md"
esperar "palavra-chave sem nada na linha, caminho na seguinte" "$(printf 'O backlog\n`notas.md`\n' > "$P/CLAUDE.md"; run "$P")" "backlog${TAB}$P/BACKLOG.md"

mkdir -p "$P/docs/claude"; : > "$P/docs/claude/s.md"
printf 'backlog v3 + fusão, ver [docs/claude/s.md](docs/claude/s.md) para o resto\n' > "$P/CLAUDE.md"
esperar "prosa com «backlog» e um ficheiro que existe ao lado: nenhum" "$(run "$P")" "nenhum"
novo; : > "$P/BACKLOG.md"; : > "$P/x.md"
printf 'Ver `BACKLOG.md` e `x.md` para mais.\n' > "$P/CLAUDE.md"
esperar "palavra-chave dentro de crases não conta (só cai no BACKLOG.md por convenção)" "$(run "$P")" "backlog${TAB}$P/BACKLOG.md"
novo; mkdir -p "$P/docs/decisions" "$P/docs/falso"
printf '```\nO registo de decisões é `docs/falso/`\n```\n' > "$P/CLAUDE.md"
esperar "linhas dentro de blocos de código não contam" "$(run "$P")" "decisoes${TAB}$P/docs/decisions"
novo; mkdir -p "$P/docs/decisions"
printf 'O registo de decisões é `docs/decisions/`\r\n' > "$P/CLAUDE.md"
esperar "CRLF" "$(run "$P")" "declarado${TAB}$P/docs/decisions"

# --- Quando o CLAUDE.md mente: declaração morta cai para a fonte seguinte
novo; : > "$P/BACKLOG.md"
printf 'O registo de decisões é `docs/nao-existe/`\n' > "$P/CLAUDE.md"
esperar "caminho que não existe: cai para o backlog" "$(run "$P")" "backlog${TAB}$P/BACKLOG.md"
novo; mkdir -p "$P/docs/decisions"
printf 'O registo de decisões é `docs/nao-existe/`\n' > "$P/CLAUDE.md"
esperar "caminho que não existe: cai para docs/decisions" "$(run "$P")" "decisoes${TAB}$P/docs/decisions"
novo; printf 'O registo de decisões é `docs/nao-existe/`\n' > "$P/CLAUDE.md"
esperar "caminho que não existe e nada mais: nenhum" "$(run "$P")" "nenhum"
novo; mkdir -p "$P/docs/pasta"; : > "$P/BACKLOG.md"
printf 'O backlog é `docs/pasta/`\n' > "$P/CLAUDE.md"
esperar "backlog que é um directório: nenhum, não cai para o BACKLOG.md" "$(run "$P")" "nenhum"
novo; mkdir -p "$P/docs/pasta"
printf 'O registo de decisões é `docs/pasta/`\n' > "$P/CLAUDE.md"
esperar "registo de decisões que é um directório que existe: aceite" "$(run "$P")" "declarado${TAB}$P/docs/pasta"
novo; : > "$P/BACKLOG.md"; : > "$P/CLAUDE.md"
esperar "CLAUDE.md vazio: cai para o backlog" "$(run "$P")" "backlog${TAB}$P/BACKLOG.md"
for amostra in 'O registo de decisões é ``' 'O backlog é ` `' 'O backlog é `a b.md`' 'O registo de decisões é `$(x)`' 'O registo de decisões é `docs/*`' \
  'O backlog é `BACKLOG.md' 'O backlog é [BACKLOG.md](BACKLOG.md)' 'O backlog é `docs//plan.md`' 'O backlog é `./BACKLOG.md/./x`'; do
  printf '%s\n' "$amostra" > "$P/CLAUDE.md"
  esperar "declaração que não se honra dá nenhum, não o BACKLOG.md: $amostra" "$(run "$P")" "nenhum"
done

# --- Declaração perigosa: nenhum, nunca a fonte seguinte
novo; mkdir -p "$P/docs/decisions" "$P/fora"; : > "$P/BACKLOG.md"; : > "$P/fora/ext.md"; : > "$T/ext$n.md"
printf 'O backlog é `%s/ext%s.md`\n' "$T" "$n" > "$P/CLAUDE.md"
esperar "absoluto fora do projecto: nenhum" "$(run "$P")" "nenhum"
printf 'O backlog é `%s/fora/ext.md`\n' "$P" > "$P/CLAUDE.md"
esperar "absoluto mesmo dentro do projecto: nenhum" "$(run "$P")" "nenhum"
printf 'O registo de decisões é `/etc/hosts`\n' > "$P/CLAUDE.md"
esperar "absoluto /etc/hosts: nenhum" "$(run "$P")" "nenhum"
printf 'O backlog é `~/BACKLOG.md`\n' > "$P/CLAUDE.md"
esperar "til: nenhum" "$(run "$P")" "nenhum"
printf 'O backlog é `../ext%s.md`\n' "$n" > "$P/CLAUDE.md"
esperar "../ fora do projecto: nenhum" "$(run "$P")" "nenhum"
printf 'O backlog é `fora/../BACKLOG.md`\n' > "$P/CLAUDE.md"
esperar ".. mesmo que volte a entrar: nenhum" "$(run "$P")" "nenhum"
printf 'O backlog é `..`\n' > "$P/CLAUDE.md"
esperar "o directório pai: nenhum" "$(run "$P")" "nenhum"
printf 'O registo de decisões é `.`\n' > "$P/CLAUDE.md"
esperar "a raiz do projecto não é destino: nenhum" "$(run "$P")" "nenhum"
ln -s "$T/ext$n.md" "$P/fora/link.md"
printf 'O backlog é `fora/link.md`\n' > "$P/CLAUDE.md"
esperar "symlink de ficheiro que aponta para fora: nenhum" "$(run "$P")" "nenhum"
ln -s "$T" "$P/dirlink"
printf 'O registo de decisões é `dirlink/`\n' > "$P/CLAUDE.md"
esperar "symlink de directório que aponta para fora: nenhum" "$(run "$P")" "nenhum"
printf 'O backlog é `dirlink/ext%s.md`\n' "$n" > "$P/CLAUDE.md"
esperar "ficheiro por um symlink de directório que sai: nenhum" "$(run "$P")" "nenhum"
ln -s ../BACKLOG.md "$P/fora/dentro.md"
printf 'O backlog é `fora/dentro.md`\n' > "$P/CLAUDE.md"
esperar "symlink que aponta para dentro do projecto: aceite, caminho físico" "$(run "$P")" "declarado${TAB}$P/BACKLOG.md"
novo; ln -s "$T/ext$((n-1)).md" "$P/BACKLOG.md"
esperar "BACKLOG.md por convenção a apontar para fora: nenhum" "$(run "$P")" "nenhum"
novo; mkdir -p "$P/docs"; ln -s "$T" "$P/docs/decisions"
esperar "docs/decisions por convenção a apontar para fora: nenhum" "$(run "$P")" "nenhum"
novo; : > "$P/BACKLOG.md"; mkdir -p "$P/docs/decisions" "$P/docs/b"
printf 'O backlog é `BACKLOG.md`\nO registo de decisões é `docs/decisions/`\n' > "$P/CLAUDE.md"
esperar "duas linhas com destinos diferentes: nenhum" "$(run "$P")" "nenhum"
printf 'O backlog é `BACKLOG.md`\nO backlog é também `./BACKLOG.md`\n' > "$P/CLAUDE.md"
esperar "duas linhas com o mesmo destino: declarado" "$(run "$P")" "declarado${TAB}$P/BACKLOG.md"
printf 'O backlog é `BACKLOG.md`\nO backlog é `docs/nao-existe.md`\n' > "$P/CLAUDE.md"
esperar "uma linha viva e outra morta: o vivo" "$(run "$P")" "declarado${TAB}$P/BACKLOG.md"

# --- Read-only e argumentos
novo; mkdir -p "$P/docs"; printf 'O registo de decisões é `docs/decisions/`\nO backlog é `docs/BACKLOG.md`\n' > "$P/CLAUDE.md"
ANTES="$(cd "$P" && find . | LC_ALL=C sort | tr '\n' ' ')$(cat "$P/CLAUDE.md" | cksum)"
run "$P" >/dev/null
DEPOIS="$(cd "$P" && find . | LC_ALL=C sort | tr '\n' ' ')$(cat "$P/CLAUDE.md" | cksum)"
[ "$ANTES" = "$DEPOIS" ] && [ ! -e "$P/docs/decisions" ] && [ ! -e "$P/docs/BACKLOG.md" ] && [ ! -e "$P/BACKLOG.md" ] && ok "read-only: não cria destinos nem directórios" || bad "read-only"
esperar "declarados que não existem e nada mais: nenhum" "$(run "$P")" "nenhum"
[ "$(run "$P" | wc -l | tr -d ' ')" = 1 ] && ok "saída numa linha" || bad "saída em várias linhas"
bash "$DEST" >/dev/null 2>&1; esperar "sem argumentos: exit 2" "$?" "2"
bash "$DEST" --cwd >/dev/null 2>&1; esperar "--cwd sem valor: exit 2" "$?" "2"
bash "$DEST" --foo x >/dev/null 2>&1; esperar "opção desconhecida: exit 2" "$?" "2"
r="$(bash "$DEST" --cwd "$T/nao-existe" 2>/dev/null)"; rc=$?
esperar "cwd inexistente: nenhum, exit 0" "$r:$rc" "nenhum:0"
novo; : > "$P/BACKLOG.md"; ln -s "$P" "$T/atalho"
esperar "cwd por symlink: caminho físico" "$(run "$T/atalho")" "backlog${TAB}$P/BACKLOG.md"
r="$(cd "$P" && bash "$DEST" --cwd . 2>/dev/null | cut -f1,2)"; esperar "cwd relativo: caminho absoluto" "$r" "backlog${TAB}$P/BACKLOG.md"
novo; mkdir -p "$P/docs com espaço"; : > "$P/docs com espaço/BACKLOG.md"
printf 'O backlog é `docs com espaço/BACKLOG.md`\n' > "$P/CLAUDE.md"
esperar "caminho com espaços: não é caminho declarável" "$(run "$P")" "nenhum"
novo; : > "$P/BACKLOG.md"
r="$(bash "$DEST" --cwd "$P" 2>&1 >/dev/null)"; esperar "caminho feliz não escreve em stderr" "$r" ""

# --- cwd acima do repositório: desce aos subdirectórios com .git (nunca sobe)
novo; mkdir -p "$P/repo/.git" "$P/repo/docs/decisions" "$P/outro/.git"
esperar "cwd sem destino, um repositório abaixo com destino: esse" "$(run "$P")" "decisoes${TAB}$P/repo/docs/decisions"
esperar "o repositório abaixo, só com .git e sem destino, é ignorado" "$(run "$P/outro")" "nenhum"
: > "$P/BACKLOG.md"
esperar "o destino do próprio cwd ganha ao do repositório abaixo" "$(run "$P")" "backlog${TAB}$P/BACKLOG.md"
rm "$P/BACKLOG.md"
mkdir -p "$P/repo2/.git"; : > "$P/repo2/BACKLOG.md"
esperar "dois repositórios abaixo com destino: nenhum" "$(run "$P")" "nenhum"
rm -rf "$P/repo2/.git"; printf 'gitdir: /algures/.git/worktrees/x\n' > "$P/repo2/.git"
esperar "um .git que é ficheiro (worktree) não conta" "$(run "$P")" "decisoes${TAB}$P/repo/docs/decisions"
novo; mkdir -p "$P/a/b/.git" "$P/a/b/docs/decisions"
esperar "um repositório a dois níveis abaixo não é procurado" "$(run "$P")" "nenhum"
novo; mkdir -p "$P/repo/.git" "$P/repo/docs/decisions"; : > "$P/ext.md"; : > "$P/BACKLOG.md"
printf 'O backlog é `/etc/hosts`\n' > "$P/CLAUDE.md"
esperar "declaração perigosa no cwd: nenhum, não desce" "$(run "$P")" "nenhum"
rm "$P/BACKLOG.md" "$P/CLAUDE.md"; mkdir -p "$P/rep3/.git"; ln -s "$T" "$P/rep3/BACKLOG.md"
esperar "um repositório abaixo com destino perigoso: nenhum" "$(run "$P")" "nenhum"
novo; mkdir -p "$P/repo/.git/x"; : > "$P/repo/BACKLOG.md"; ln -s "$P/repo" "$P/atalho"
esperar "cwd é um symlink para um repositório, que tem destino" "$(run "$P/atalho")" "backlog${TAB}$P/repo/BACKLOG.md"

# --- Camada 1: o alvo tem de ser .md ou directório, e nunca .git, .env* nem CLAUDE.md (as sete amostras da revisão)
novo; mkdir -p "$P/.git" "$P/src" "$P/docs"; : > "$P/.env"; : > "$P/.git/config"; : > "$P/src/a.py"; : > "$P/docs/plan.md"; : > "$P/package.json"; : > "$P/BACKLOG.md"
decl() { printf '%s\n' "$1" > "$P/CLAUDE.md"; run "$P"; }
esperar "amostra 1: .env" "$(decl 'Segredos nunca no backlog nem em `.env`')" "nenhum"
esperar "amostra 2: .git/config" "$(decl 'backlog em `.git/config`')" "nenhum"
esperar "amostra 3: o próprio CLAUDE.md" "$(decl 'O registo de decisões não está no `CLAUDE.md`')" "nenhum"
esperar "amostra 4: src/a.py" "$(decl 'backlog: nunca `src/a.py`')" "nenhum"
esperar "package.json" "$(decl 'O backlog é `package.json`')" "nenhum"
esperar "amostra 5: prosa com .md real passa a camada 1 (a camada 2 mostra a linha)" "$(decl 'Sem backlog, ver `docs/plan.md`')" "declarado${TAB}$P/docs/plan.md"
esperar "amostra 6: comentário HTML não é declaração" "$(decl '<!-- backlog `docs/plan.md` -->')" "backlog${TAB}$P/BACKLOG.md"
esperar ".env.md também recusado" "$(: > "$P/.env.md"; decl 'O backlog é `.env.md`')" "nenhum"
esperar "ENV em maiúsculas e CLAUDE.md em minúsculas recusados" "$(decl 'O backlog é `claude.md`')" "nenhum"
esperar "CLAUDE.md numa subpasta também" "$(mkdir -p "$P/sub"; : > "$P/sub/CLAUDE.md"; decl 'O backlog é `sub/CLAUDE.md`')" "nenhum"
esperar "directório .git" "$(decl 'O registo de decisões é `.git/`')" "nenhum"
ln -s ../.git/config "$P/docs/atalho.md"
esperar "symlink .md que aponta para .git/config" "$(decl 'O backlog é `docs/atalho.md`')" "nenhum"
ln -s ../CLAUDE.md "$P/docs/instr.md"
esperar "symlink .md que aponta para o CLAUDE.md" "$(decl 'O backlog é `docs/instr.md`')" "nenhum"
esperar "alvo recusado inexistente cai para a fonte seguinte" "$(decl 'O backlog é `nao-existe.py`')" "backlog${TAB}$P/BACKLOG.md"
# --- Camada 2: a linha que justificou o declarado e a raiz saem na saída
r="$(printf 'Sem backlog, ver `docs/plan.md`\n' > "$P/CLAUDE.md"; runc "$P")"
esperar "saída declarado: tipo, caminho, raiz e linha" "$r" "declarado${TAB}$P/docs/plan.md${TAB}$P${TAB}Sem backlog, ver \`docs/plan.md\`"
r="$(printf '\t**O backlog:**\t`docs/plan.md`  \r\n' > "$P/CLAUDE.md"; runc "$P")"
esperar "a linha vai sem tabs, sem espaços nas pontas e sem CR" "$r" "declarado${TAB}$P/docs/plan.md${TAB}$P${TAB}**O backlog:** \`docs/plan.md\`"
rm "$P/CLAUDE.md"
esperar "backlog por convenção: três colunas" "$(runc "$P")" "backlog${TAB}$P/BACKLOG.md${TAB}$P"
novo; mkdir -p "$P/repo/.git"; : > "$P/repo/BACKLOG.md"
esperar "a raiz de um repositório abaixo do cwd vem na saída" "$(runc "$P")" "backlog${TAB}$P/repo/BACKLOG.md${TAB}$P/repo"

# --- Comentários HTML
novo; : > "$P/BACKLOG.md"; : > "$P/notas.md"
decl() { printf '%s\n' "$1" > "$P/CLAUDE.md"; run "$P"; }
esperar "comentário numa linha" "$(decl 'x <!-- O backlog é `notas.md` --> y')" "backlog${TAB}$P/BACKLOG.md"
esperar "texto fora do comentário na mesma linha continua a contar" "$(decl 'O backlog é `notas.md` <!-- nota -->')" "declarado${TAB}$P/notas.md"
esperar "comentário antes da declaração na mesma linha" "$(decl '<!-- nota --> O backlog é `notas.md`')" "declarado${TAB}$P/notas.md"
printf '<!--\nO backlog é `notas.md`\n-->\n' > "$P/CLAUDE.md"
esperar "comentário em várias linhas" "$(run "$P")" "backlog${TAB}$P/BACKLOG.md"
printf '<!--\nO backlog é `notas.md`\n-->\nO backlog é `BACKLOG.md`\n' > "$P/CLAUDE.md"
esperar "depois do comentário em várias linhas volta a contar" "$(run "$P")" "declarado${TAB}$P/BACKLOG.md"
printf '<!-- sem fecho\nO backlog é `notas.md`\n' > "$P/CLAUDE.md"
esperar "comentário sem fecho esconde o resto" "$(run "$P")" "backlog${TAB}$P/BACKLOG.md"

# --- Cercas de código
novo; : > "$P/BACKLOG.md"; : > "$P/notas.md"
printf '````\n```\nO backlog é `notas.md`\n```\n````\n' > "$P/CLAUDE.md"
esperar "cerca de 4 crases com uma de 3 lá dentro: tudo é código" "$(run "$P")" "backlog${TAB}$P/BACKLOG.md"
printf '````\n```\nx\n```\n````\nO backlog é `notas.md`\n' > "$P/CLAUDE.md"
esperar "depois da cerca de 4 volta a contar" "$(run "$P")" "declarado${TAB}$P/notas.md"
printf '> ```\n> O backlog é `notas.md`\n> ```\n' > "$P/CLAUDE.md"
esperar "cerca dentro de citação" "$(run "$P")" "backlog${TAB}$P/BACKLOG.md"
printf '~~~~\n~~~\nO backlog é `notas.md`\n~~~\n~~~~\n' > "$P/CLAUDE.md"
esperar "cerca de tis" "$(run "$P")" "backlog${TAB}$P/BACKLOG.md"
printf '```\nO backlog é `notas.md`\n~~~\nO backlog é `notas.md`\n```\n' > "$P/CLAUDE.md"
esperar "uma cerca de tis não fecha uma de crases" "$(run "$P")" "backlog${TAB}$P/BACKLOG.md"
printf '```sh\nx\n```\nO backlog é `notas.md`\n' > "$P/CLAUDE.md"
esperar "cerca com linguagem e depois texto" "$(run "$P")" "declarado${TAB}$P/notas.md"
printf '```\nO backlog é `notas.md`\n' > "$P/CLAUDE.md"
esperar "cerca sem fecho esconde o resto" "$(run "$P")" "backlog${TAB}$P/BACKLOG.md"

# --- Duas palavras-chave na mesma linha são tão ambíguas como em linhas diferentes
novo; : > "$P/BACKLOG.md"; : > "$P/notas.md"; mkdir -p "$P/docs/decisions"
esperar "backlog e registo de decisões com um caminho: nenhum" "$(decl 'O backlog e o registo de decisões vivem em `notas.md`')" "nenhum"
esperar "duas palavras-chave, cada uma com o seu caminho: nenhum" "$(decl 'O backlog é `BACKLOG.md`, o registo de decisões é `docs/decisions/`')" "nenhum"
esperar "a mesma palavra-chave duas vezes: nenhum" "$(decl 'O backlog, o nosso backlog, é `notas.md`')" "nenhum"
esperar "só uma tem caminho: aceite" "$(decl 'Sobre o registo de decisões: o backlog; ver `notas.md`')" "backlog${TAB}$P/BACKLOG.md"
esperar "BACKLOG.md entre crases não conta como segunda palavra-chave" "$(decl 'O backlog é `BACKLOG.md`')" "declarado${TAB}$P/BACKLOG.md"
esperar "BACKLOG.md sem crases não conta como segunda palavra-chave" "$(decl 'O backlog é BACKLOG.md.')" "declarado${TAB}$P/BACKLOG.md"

# --- A janela da 4.ª coluna contém a palavra-chave e o caminho, e nunca parte um carácter
novo; mkdir -p "$P/docs"; : > "$P/docs/plan.md"
col4() { bash "$DEST" --cwd "$P" 2>/dev/null | cut -f4; }
valido() { printf '%s' "$1" | iconv -f UTF-8 -t UTF-8 >/dev/null 2>&1; }
for amostra in "a:400:a:400" "é:130:é:130" "x:1:é:300" "é:300:x:1" "a:0:a:400" "a:400:a:0" "é:119:é:119"; do
  IFS=: read -r c1 n1 c2 n2 <<EOT
$amostra
EOT
  printf '%s O registo de decisões é `docs/plan.md` %s\n' "$(pad "$n1" "$c1")" "$(pad "$n2" "$c2")" > "$P/CLAUDE.md"
  r="$(col4)"
  case "$r" in *"registo de decisões é \`docs/plan.md\`"*) ok "janela ($amostra) contém palavra-chave e caminho";; *) bad "janela ($amostra) sem a declaração: $r";; esac
  valido "$r" && ok "janela ($amostra) é UTF-8 válido" || bad "janela ($amostra) parte um carácter"
  [ "$(printf '%s' "$r" | wc -c | tr -d ' ')" -le 246 ] && ok "janela ($amostra) cabe em 246 bytes" || bad "janela ($amostra) comprida: $(printf '%s' "$r" | wc -c)"
done
printf '%s O registo de decisões é `docs/plan.md` %s\n' "$(pad 400 a)" "$(pad 400 a)" > "$P/CLAUDE.md"; r="$(col4)"
case "$r" in "..."*"..."*) [ "${r%...}" != "$r" ] && ok "corta dos dois lados: «...» no início e no fim" || bad "sem «...» no fim: $r";; *) bad "sem «...»: $r";; esac
printf 'O registo de decisões é `docs/plan.md` %s\n' "$(pad 400 a)" > "$P/CLAUDE.md"; r="$(col4)"
case "$r" in "O registo"*"...") ok "corta só à direita: sem «...» no início";; *) bad "início: $r";; esac
printf '%s O registo de decisões é `docs/plan.md`\n' "$(pad 400 a)" > "$P/CLAUDE.md"; r="$(col4)"
case "$r" in "..."*"plan.md\`") ok "corta só à esquerda: sem «...» no fim";; *) bad "fim: $r";; esac
printf 'O registo de decisões é `docs/plan.md`\n' > "$P/CLAUDE.md"; r="$(col4)"
esperar "linha curta vai inteira, sem «...»" "$r" 'O registo de decisões é `docs/plan.md`'
printf '%s O registo de decisões é `docs/plan.md` %s\n' "$(pad 400 é)" "$(pad 400 é)" > "$P/CLAUDE.md"
r="$(bash "$DEST" --cwd "$P" 2>/dev/null | cut -f4 | cut -c1-1000)"; valido "$r" && ok "a coluna passa por cut sem rebentar" || bad "cut"

# --- Hardlink do CLAUDE.md não é destino: o inode decide, não o nome
novo; : > "$P/BACKLOG.md"; printf 'Registo de decisões em `hl.md`\n' > "$P/CLAUDE.md"; ln "$P/CLAUDE.md" "$P/hl.md"
esperar "hardlink do CLAUDE.md: nenhum" "$(run "$P")" "nenhum"
rm "$P/hl.md"; : > "$P/hl.md"
esperar "ficheiro com outro inode e o mesmo nome: aceite" "$(run "$P")" "declarado${TAB}$P/hl.md"
novo; printf 'Registo de decisões em `hl.md`\n' > "$P/CLAUDE.md"; ln "$P/CLAUDE.md" "$P/hl.md"; ln -s hl.md "$P/sl.md"
printf 'Registo de decisões em `sl.md`\n' > "$P/outro.txt"; ln -f "$P/CLAUDE.md" "$P/hl.md"
esperar "hardlink sem mais nada no projecto: nenhum" "$(run "$P")" "nenhum"

# --- --todos: todas as fontes, pela mesma precedência; a primeira linha é a saída sem a flag
todos() { bash "$DEST" --cwd "$1" --todos 2>/dev/null | cut -f1,2; }
novo
mkdir -p "$P/docs/decisions" "$P/design-review" "$P/docs/outro"; : > "$P/BACKLOG.md"; : > "$P/design-review/00-registo.md"; : > "$P/docs/outro/notas.md"
printf '# Proj\n\nO registo de decisões deste repositório é `docs/outro/notas.md`.\n' > "$P/CLAUDE.md"
esperar "--todos: as cinco fontes, pela ordem de precedência" "$(todos "$P" | tr '\n' ' ')" "declarado${TAB}$P/docs/outro/notas.md backlog${TAB}$P/BACKLOG.md decisoes${TAB}$P/docs/decisions design-review${TAB}$P/design-review/00-registo.md "
esperar "--todos: a primeira linha é a saída sem a flag (linha inteira, colunas incluídas)" "$(bash "$DEST" --cwd "$P" --todos 2>/dev/null | head -1)" "$(runc "$P")"
esperar "--todos lista mais de uma fonte onde elas existem" "$(todos "$P" | wc -l | tr -d ' ')" "4"
esperar "--todos: todas as linhas trazem a raiz na 3.ª coluna" "$(bash "$DEST" --cwd "$P" --todos 2>/dev/null | cut -f3 | sort -u)" "$P"
rm "$P/CLAUDE.md"; rm "$P/BACKLOG.md"
esperar "--todos sem declarado nem backlog: decisoes e design-review, por esta ordem" "$(todos "$P" | tr '\n' ' ')" "decisoes${TAB}$P/docs/decisions design-review${TAB}$P/design-review/00-registo.md "
novo; : > "$P/BACKLOG.md"
esperar "--todos com uma só fonte: uma só linha" "$(todos "$P")" "backlog${TAB}$P/BACKLOG.md"
novo; esperar "--todos sem destino nenhum: nenhum" "$(todos "$P")" "nenhum"
bash "$DEST" --cwd "$P" --todos >/dev/null 2>&1; esperar "--todos: nenhum sai com exit 0" "$?" "0"
# o declarado que aponta para uma fonte por convenção não a duplica
novo; : > "$P/BACKLOG.md"; mkdir -p "$P/docs/decisions"
printf 'O backlog deste repositório é `BACKLOG.md`\n' > "$P/CLAUDE.md"
esperar "--todos: declarado e backlog com o mesmo caminho dão uma só linha" "$(todos "$P" | tr '\n' ' ')" "declarado${TAB}$P/BACKLOG.md decisoes${TAB}$P/docs/decisions "
# a recusa do declarado mantém-se: com a flag, também é nenhum (a primeira linha não muda)
novo; : > "$P/BACKLOG.md"; : > "$P/.env"; printf 'O backlog é `.env`\n' > "$P/CLAUDE.md"
esperar "--todos: declarado recusado dá nenhum, como sem a flag" "$(todos "$P")" "$(run "$P")"
esperar "--todos: declarado recusado é mesmo nenhum" "$(todos "$P")" "nenhum"
# a flag no meio dos argumentos e sozinha
novo; : > "$P/BACKLOG.md"
esperar "--todos antes do --cwd" "$(bash "$DEST" --todos --cwd "$P" 2>/dev/null | cut -f1,2)" "backlog${TAB}$P/BACKLOG.md"
bash "$DEST" --todos >/dev/null 2>&1; esperar "--todos sem --cwd: exit 2" "$?" "2"
# um repositório abaixo do --cwd: todas as fontes dele, com a raiz dele
novo; mkdir -p "$P/repo/.git" "$P/repo/docs/decisions"; : > "$P/repo/BACKLOG.md"
esperar "--todos desce ao repositório abaixo e lista as suas fontes" "$(todos "$P" | tr '\n' ' ')" "backlog${TAB}$P/repo/BACKLOG.md decisoes${TAB}$P/repo/docs/decisions "
esperar "--todos desce: a raiz é a do repositório" "$(bash "$DEST" --cwd "$P" --todos 2>/dev/null | cut -f3 | sort -u)" "$P/repo"
# dois repositórios com destino: nenhum, como sem a flag
novo; mkdir -p "$P/a/.git" "$P/b/.git"; : > "$P/a/BACKLOG.md"; : > "$P/b/BACKLOG.md"
esperar "--todos com dois repositórios com destino: nenhum" "$(todos "$P")" "nenhum"
# uma fonte seguinte perigosa (BACKLOG.md é um symlink para fora) salta-se; a primeira linha não muda
novo; mkdir -p "$P/docs/decisions"; printf 'x\n' > "$T/fora-$n.md"; ln -s "$T/fora-$n.md" "$P/BACKLOG.md"
esperar "sem a flag, o BACKLOG.md que sai do projecto dá nenhum" "$(run "$P")" "nenhum"
novo; mkdir -p "$P/docs/decisions" "$P/design-review"; : > "$P/design-review/00-registo.md"; : > "$P/CLAUDE.md"
printf 'O registo de decisões é `docs/decisions`\n' > "$P/CLAUDE.md"; printf 'x\n' > "$T/fora-$n.md"; ln -s "$T/fora-$n.md" "$P/BACKLOG.md"
esperar "--todos: uma fonte seguinte que sai do projecto salta-se, o declarado fica" "$(todos "$P" | head -1)" "declarado${TAB}$P/docs/decisions"
esperar "--todos: o que vem a seguir ao perigoso continua a listar-se" "$(todos "$P" | tail -1)" "design-review${TAB}$P/design-review/00-registo.md"

echo "$PASS ok, $FAIL falhas"
[ "$FAIL" = 0 ]
