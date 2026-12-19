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
run() { bash "$DEST" --cwd "$1" 2>/dev/null; }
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
novo; mkdir -p "$P/docs"
printf 'O backlog vive num sítio que ainda não decidimos; `docs/` é só specs.\n' > "$P/CLAUDE.md"
esperar "o caminho depois de pontuação de frase não é o declarado" "$(run "$P")" "nenhum"
printf 'O backlog (ver tópicos) tem `docs/` como parente.\n' > "$P/CLAUDE.md"
esperar "o caminho depois de parêntesis não é o declarado" "$(run "$P")" "nenhum"
printf 'O backlog dos tópicos — mais `docs/` no resto.\n' > "$P/CLAUDE.md"
esperar "o caminho depois de travessão não é o declarado" "$(run "$P")" "nenhum"
printf 'O backlog v3 e a fusão tópicos entre repositórios e o resto do que se discutiu aqui ontem a tarde `docs/`\n' > "$P/CLAUDE.md"
esperar "o caminho a mais de 80 bytes da palavra-chave não é o declarado" "$(run "$P")" "nenhum"
printf 'O backlog está descrito em [docs/](docs/) hoje.\n' > "$P/CLAUDE.md"
esperar "ligação markdown não é um caminho declarado" "$(run "$P")" "nenhum"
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
esperar "backlog que é um directório: cai para o backlog por convenção" "$(run "$P")" "backlog${TAB}$P/BACKLOG.md"
novo; mkdir -p "$P/docs/pasta"
printf 'O registo de decisões é `docs/pasta/`\n' > "$P/CLAUDE.md"
esperar "registo de decisões que é um directório que existe: aceite" "$(run "$P")" "declarado${TAB}$P/docs/pasta"
novo; : > "$P/BACKLOG.md"; : > "$P/CLAUDE.md"
esperar "CLAUDE.md vazio: cai para o backlog" "$(run "$P")" "backlog${TAB}$P/BACKLOG.md"
printf 'O registo de decisões é ``\nO backlog é ` `\nO backlog é `a b.md`\nO registo de decisões é `$(x)`\n' > "$P/CLAUDE.md"
esperar "crases vazias ou com formas que não são caminhos: cai para o backlog" "$(run "$P")" "backlog${TAB}$P/BACKLOG.md"
printf 'O registo de decisões é `docs/*`\n' > "$P/CLAUDE.md"
esperar "glob não é caminho" "$(run "$P")" "backlog${TAB}$P/BACKLOG.md"
printf 'O backlog é `BACKLOG.md\n' > "$P/CLAUDE.md"
esperar "crase sem fecho" "$(run "$P")" "backlog${TAB}$P/BACKLOG.md"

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
esperar "a raiz do projecto não é destino: cai para o backlog" "$(run "$P")" "backlog${TAB}$P/BACKLOG.md"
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
r="$(cd "$P" && bash "$DEST" --cwd . 2>/dev/null)"; esperar "cwd relativo: caminho absoluto" "$r" "backlog${TAB}$P/BACKLOG.md"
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

echo "$PASS ok, $FAIL falhas"
[ "$FAIL" = 0 ]
