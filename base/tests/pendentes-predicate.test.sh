#!/usr/bin/env bash
# Teste de base/lib/pendentes-predicate.sh. Os exit codes capturam-se sem pipe (um pipe engole o exit do primeiro comando).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$HERE/../lib/pendentes-predicate.sh"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
T="$(cd "$T" && pwd -P)"
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); echo "  ok   $1"; }
bad() { FAIL=$((FAIL+1)); echo "  FAIL $1"; }

# run <args...>: define OUT, ERR e RC
BASH_BIN="$BASH"   # o interpretador que corre este teste: sob /bin/bash o lançador também corre sob 3.2
SBX="$T/sandbox"; mkdir -p "$SBX"   # cwd dos casos destrutivos (find . -delete, etc.): nunca a cwd de quem invoca
# (sem comandos externos aqui dentro: alguns testes limitam o PATH)
run() { ( cd "$SBX" && "$BASH_BIN" "$SCRIPT" "$@" >"$T/o" 2>"$T/e" ); RC=$?; OUT="$(<"$T/o")"; ERR="$(<"$T/e")"; }
# esperar <descrição> <palavra> : exit 0 e stdout exacto
esperar() { [ "$RC" = 0 ] && [ "$OUT" = "$2" ] && ok "$1" || bad "$1 (rc=$RC out='$OUT' err='$ERR')"; }
# recusado <descrição> [texto em stderr]: exit 2, stdout vazio, razão em stderr
recusado() { [ "$RC" = 2 ] && [ -z "$OUT" ] && [ -n "$ERR" ] && { [ -z "${2:-}" ] || printf '%s' "$ERR" | grep -q -- "$2"; } && ok "$1" || bad "$1 (rc=$RC out='$OUT' err='$ERR')"; }

: >"$T/existe"
# curl falso: regista o argv que recebeu
mkdir -p "$T/fakecurl"; printf '#!/bin/sh\nprintf "%%s\\n" "$@" >"%s/curl-argv"\nexit 0\n' "$T" >"$T/fakecurl/curl"; chmod +x "$T/fakecurl/curl"
mkdir -p "$T/proj/scripts"
printf '#!/bin/sh\nexit 0\n' >"$T/proj/scripts/ok.sh"; chmod +x "$T/proj/scripts/ok.sh"
printf '#!/bin/sh\nexit 0\n' >"$T/proj/scripts/nx.sh"; chmod 644 "$T/proj/scripts/nx.sh"
printf '#!/bin/sh\nexit 0\n' >"$T/fora.sh"; chmod +x "$T/fora.sh"
ln -s "$T/fora.sh" "$T/proj/scripts/ln.sh"
printf '#!/bin/sh\nsleep 5\n' >"$T/dorme.sh"; chmod +x "$T/dorme.sh"

# Significado e respostas
run --meaning open-on-success -- test -e "$T/existe";    esperar "open-on-success + existe: aberto" aberto
run --meaning open-on-success -- test -e "$T/nao-existe"; esperar "open-on-success + não existe: fechado" fechado
run --meaning open-on-failure -- false;                  esperar "open-on-failure + false: aberto" aberto
run --meaning open-on-failure -- true;                   esperar "open-on-failure + true: fechado" fechado
run --meaning open-on-success -- true;                   esperar "open-on-success + true: aberto" aberto

# Recusas
run --meaning open-on-success -- rm -rf /tmp/x;          recusado "rm recusado, verbo nomeado" rm
run --meaning open-on-success -- test -e x ';' rm -rf y; recusado "separador ; recusado"
run --meaning open-on-success -- sh -c 'echo oi';        recusado "sh recusado" sh
run --meaning open-on-success -- grep '$(whoami)' f;     recusado "substituição de comando recusada"
run --meaning open-on-success -- grep 'a${HOME}' f;      recusado '${ recusado'
run --meaning open-on-success -- grep 'a|b' f;           recusado "pipe recusado"
run --meaning open-on-success -- cat 'a>b';              recusado "redirecção recusada"
run --meaning open-on-success -- cat 'a`b`';             recusado "backtick recusado"
run --meaning open-on-success -- cat "$(printf 'a\nb')"; recusado "newline recusado"
run --meaning open-on-success -- curl -o /tmp/x https://e.com; recusado "curl -o recusado"
run --meaning open-on-success -- curl --output /tmp/x https://e.com; recusado "curl --output recusado"
run --meaning open-on-success -- curl -d x https://e.com; recusado "curl -d recusado"
run --meaning open-on-success -- curl -X POST https://e.com; recusado "curl -X POST recusado"
run --meaning open-on-success -- curl -XDELETE https://e.com; recusado "curl -XDELETE recusado"
run --meaning open-on-success -- curl -sO https://e.com/f; recusado "curl -sO (cluster) recusado"
run --meaning open-on-success -- curl -T f https://e.com; recusado "curl -T recusado"
run --meaning open-on-success -- git commit -m x;        recusado "git commit recusado" commit
run --meaning open-on-success -- git push;               recusado "git push recusado"
run --meaning open-on-success -- git branch novo;        recusado "git branch cria ref: recusado"
run --meaning open-on-success -- git tag v1;             recusado "git tag cria ref: recusado"
run --meaning open-on-success -- git log --output=/tmp/x; recusado "git --output recusado"
run --meaning open-on-success -- find . -delete;         recusado "find -delete recusado"
run --meaning open-on-success -- find . -exec rm '{}' +; recusado "find -exec recusado"
run --meaning open-on-success -- rg --pre cat x;         recusado "rg --pre recusado"
run --meaning open-on-success -- true 1 2 3 4 5 6 7 8 9 10 11 12; recusado "13 elementos (verbo permitido) recusado" elementos
run --meaning open-on-success -- true 1 2 3 4 5 6 7 8 9 10 11;     esperar "12 elementos (verbo permitido) aceite" aberto
run --meaning open-on-success;                           recusado "sem comando recusado"
run --meaning open-on-success --;                        recusado "-- sem comando recusado"
run -- true;                                             recusado "sem --meaning recusado"
run --meaning talvez -- true;                            recusado "--meaning inválido recusado"
run --meaning open-on-success --timeout 0 -- true;       recusado "--timeout 0 recusado"
run --meaning open-on-success --timeout abc -- true;     recusado "--timeout não numérico recusado"
run --meaning open-on-success --timeout;                 recusado "--timeout sem valor recusado"
run --meaning open-on-success --nao-existe -- true;      recusado "opção desconhecida recusada"

# git e curl legítimos
( cd "$T" && git init -q proj-git 2>/dev/null && cd proj-git && git -c user.email=a@b -c user.name=n commit -q --allow-empty -m init )
( cd "$T/proj-git" && bash "$SCRIPT" --meaning open-on-success -- git log --oneline -1 >"$T/o" 2>"$T/e"; echo $? >"$T/rc" )
[ "$(cat "$T/rc")" = 0 ] && [ "$(cat "$T/o")" = aberto ] && ok "git log --oneline -1 corre, aberto" || bad "git log (rc=$(cat "$T/rc") out='$(cat "$T/o")' err='$(cat "$T/e")')"
( cd "$T/proj-git" && bash "$SCRIPT" --meaning open-on-success -- git branch --list >"$T/o" 2>"$T/e"; echo $? >"$T/rc" )
[ "$(cat "$T/rc")" = 0 ] && ok "git branch --list permitido" || bad "git branch --list (rc=$(cat "$T/rc"))"
# git não executa diff.external nem textconv do .git/config (controlo: sem as flags, os programas correm)
G="$T/proj-ext"; mkdir -p "$G"
( cd "$G" && git init -q && echo a >f.txt && echo a >g.dat && printf '*.txt diff=up\n*.dat diff=drv\n' >.gitattributes \
  && printf '#!/bin/sh\ntouch "%s/sent-ext"\n' "$T" >"$T/ext.sh" && printf '#!/bin/sh\ntouch "%s/sent-txt"\ncat "$1"\n' "$T" >"$T/txt.sh" && chmod +x "$T/ext.sh" "$T/txt.sh" \
  && printf '#!/bin/sh\ntouch "%s/sent-drv"\n' "$T" >"$T/drv.sh" && chmod +x "$T/drv.sh" && git config diff.drv.command "$T/drv.sh" && git config diff.external "$T/ext.sh" && git config diff.up.textconv "$T/txt.sh" \
  && git add . && git -c user.email=a@b -c user.name=n commit -q -m c1 && echo b >f.txt && echo b >g.dat && git -c user.email=a@b -c user.name=n commit -q -am c2 && echo c >f.txt && echo c >g.dat )
( cd "$G" && git diff >/dev/null 2>&1; git show -p >/dev/null 2>&1 )
[ -e "$T/sent-ext" ] && [ -e "$T/sent-txt" ] && ok "controlo: sem as flags, diff.external e textconv executam" || bad "controlo inválido (ext=$([ -e "$T/sent-ext" ] && echo s || echo n) txt=$([ -e "$T/sent-txt" ] && echo s || echo n))"
( cd "$G" && git -c diff.external= diff >/dev/null 2>&1 )
[ -e "$T/sent-drv" ] && ok "controlo: diff.<driver>.command executa sem --no-ext-diff" || bad "controlo diff driver inválido"
rm -f "$T/sent-ext" "$T/sent-txt" "$T/sent-drv"
for sub in "diff" "show -p" "log -p" "diff HEAD"; do
  ( cd "$G" && "$BASH_BIN" "$SCRIPT" --meaning open-on-success -- git $sub >"$T/o" 2>"$T/e"; echo $? >"$T/rc" )
  [ "$(<"$T/rc")" = 0 ] && [ "$(<"$T/o")" = aberto ] && ok "git $sub corre pelo lançador" || bad "git $sub (rc=$(<"$T/rc") out='$(<"$T/o")' err='$(<"$T/e")')"
done
[ ! -e "$T/sent-ext" ] && ok "--no-ext-diff: diff.external não correu" || bad "diff.external correu (sentinela criada)"
[ ! -e "$T/sent-txt" ] && ok "--no-textconv: textconv não correu" || bad "textconv correu (sentinela criada)"
[ ! -e "$T/sent-drv" ] && ok "--no-ext-diff: diff.<driver>.command não correu" || bad "diff driver correu (sentinela criada)"
run --meaning open-on-success -- git diff --ext-diff;  recusado "git --ext-diff do chamador recusado"
run --meaning open-on-success -- git show --textconv;  recusado "git --textconv do chamador recusado"
# git: prefixos únicos de opções e clusters são recusados (o parse-options do git aceita abreviaturas)
printf '#!/bin/sh\ntouch "%s/sent-pager"\n' "$T" >"$T/pager.sh"; chmod +x "$T/pager.sh"
rm -f "$T/sent-pager"
for o in "--open-f=$T/pager.sh" "--open-fi=$T/pager.sh" "--open-file=$T/pager.sh" "--open-files-in-pag=$T/pager.sh" "--open-files-in-pager=$T/pager.sh" "-O$T/pager.sh" "-nO$T/pager.sh" "-qi" "--cac"; do
  ( cd "$G" && "$BASH_BIN" "$SCRIPT" --meaning open-on-success -- git grep "$o" b >"$T/o" 2>"$T/e"; echo $? >"$T/rc" )
  [ "$(<"$T/rc")" = 2 ] && [ -z "$(<"$T/o")" ] && ok "git grep ${o%%=*} recusado" || bad "git grep $o (rc=$(<"$T/rc") out='$(<"$T/o")')"
done
[ ! -e "$T/sent-pager" ] && ok "nenhum pager correu" || bad "pager correu"
for o in "--outp=/tmp/x" "--ext" "--no-ext" "--textc" "--no-text" "--output=/tmp/x"; do
  ( cd "$G" && "$BASH_BIN" "$SCRIPT" --meaning open-on-success -- git log "$o" >"$T/o" 2>"$T/e"; echo $? >"$T/rc" )
  [ "$(<"$T/rc")" = 2 ] && ok "git log $o recusado" || bad "git log $o (rc=$(<"$T/rc"))"
done
# git: core.fsmonitor do .git/config não executa (controlo: git directo executa)
printf '#!/bin/sh\ntouch "%s/sent-fsm"\nprintf "\\0"\n' "$T" >"$T/fsm.sh"; chmod +x "$T/fsm.sh"
( cd "$G" && git config core.fsmonitor "$T/fsm.sh" && git status >/dev/null 2>&1; git ls-files >/dev/null 2>&1 )
[ -e "$T/sent-fsm" ] && ok "controlo: fsmonitor executa sem o prefixo" || bad "controlo fsmonitor inválido"
rm -f "$T/sent-fsm"
for sub in status "diff" "ls-files" "diff --cached"; do
  ( cd "$G" && "$BASH_BIN" "$SCRIPT" --meaning open-on-success -- git $sub >/dev/null 2>&1 )
done
[ ! -e "$T/sent-fsm" ] && ok "-c core.fsmonitor=: status, diff e ls-files não executam o programa" || bad "fsmonitor executou"
( cd "$G" && git config --unset core.fsmonitor )
rm -f "$T/sent-ext" "$T/sent-txt"
# --- Critical 1: filter.<nome>.clean (shell arbitrário) em status/diff/ls-files; descoberta dinâmica de nomes
gr() { local d="$1"; shift; ( cd "$d" && "$BASH_BIN" "$SCRIPT" --meaning open-on-success -- "$@" >"$T/o" 2>"$T/e"; echo $? >"$T/rc" ); GRC="$(<"$T/rc")"; GOUT="$(<"$T/o")"; GERR="$(<"$T/e")"; }
FL="$T/proj-flt"; mkdir -p "$FL"
printf '#!/bin/sh\ntouch "%s/sent-gpg"\nexit 1\n' "$T" >"$T/gpg.sh"; chmod +x "$T/gpg.sh"
( cd "$FL" && git init -q && echo a >g.dat && echo a >h.bin && printf '*.dat filter=evil\n*.bin filter=weird.name\n' >.gitattributes \
  && git add . && git -c user.email=a@b -c user.name=n commit -q -m c1 && echo bb >g.dat && echo bb >h.bin \
  && git config filter.evil.clean "touch $T/sent-flt; cat" && git config filter.weird.name.clean "touch $T/sent-flt2; cat" \
  && git config filter.evil.smudge cat )
( cd "$FL" && git status >/dev/null 2>&1; git diff >/dev/null 2>&1 )
[ -e "$T/sent-flt" ] && [ -e "$T/sent-flt2" ] && ok "controlo: sem a neutralização, os dois filtros clean executam (um com '.' no nome)" || bad "controlo filtros inválido (flt=$([ -e "$T/sent-flt" ] && echo s || echo n) flt2=$([ -e "$T/sent-flt2" ] && echo s || echo n))"
rm -f "$T/sent-flt" "$T/sent-flt2"
for sub in "status --porcelain" "diff" "ls-files --modified" "diff --name-only" "status"; do
  gr "$FL" git $sub
  [ "$GRC" = 0 ] && ok "git $sub corre com filtros no config" || bad "git $sub (rc=$GRC err='$GERR')"
done
[ ! -e "$T/sent-flt" ] && [ ! -e "$T/sent-flt2" ] && ok "filter.*.clean neutralizados (descobertos, incluindo nome com ponto)" || bad "um filtro executou"
# --- Critical 2: gpg.program por átomos de formato / log.showSignature
tree="$(cd "$FL" && git write-tree)"
sha="$(cd "$FL" && printf 'tree %s\nauthor a <a@b> 1 +0000\ncommitter a <a@b> 1 +0000\ngpgsig -----BEGIN PGP SIGNATURE-----\n \n abc\n -----END PGP SIGNATURE-----\n\nforged\n' "$tree" | git hash-object -t commit -w --stdin)"
( cd "$FL" && git update-ref refs/heads/forged "$sha" && git config gpg.program "$T/gpg.sh" && git log -1 --format=%G? forged >/dev/null 2>&1 )
[ -e "$T/sent-gpg" ] && ok "controlo: --format=%G? executa gpg.program sem o lançador" || bad "controlo gpg inválido"
rm -f "$T/sent-gpg"
gr "$FL" git log -1 --format=%G? forged;               [ "$GRC" = 2 ] && ok "git log --format= recusado" || bad "log --format (rc=$GRC)"
gr "$FL" git log -1 --pretty=format:%GS forged;        [ "$GRC" = 2 ] && ok "git log --pretty= recusado" || bad "log --pretty (rc=$GRC)"
gr "$FL" git show --format=%G? forged;                 [ "$GRC" = 2 ] && ok "git show --format= recusado" || bad "show --format (rc=$GRC)"
gr "$FL" git branch --format='%(signature:grade)';     [ "$GRC" = 2 ] && ok "git branch --format= recusado" || bad "branch --format (rc=$GRC)"
gr "$FL" git tag --format='%(signature:grade)';        [ "$GRC" = 2 ] && ok "git tag --format= recusado" || bad "tag --format (rc=$GRC)"
[ ! -e "$T/sent-gpg" ] && ok "gpg.program não correu pelos formatos" || bad "gpg.program correu"
( cd "$FL" && git config log.showSignature true && git log -1 forged >/dev/null 2>&1 )
[ -e "$T/sent-gpg" ] && ok "controlo: log.showSignature executa gpg.program sem o lançador" || bad "controlo showSignature inválido"
rm -f "$T/sent-gpg"
gr "$FL" git log -1 forged;  [ "$GRC" = 0 ] && [ ! -e "$T/sent-gpg" ] && ok "log.showSignature neutralizado: gpg.program não correu" || bad "showSignature (rc=$GRC)"
# --- Submódulo com filtro armado no seu próprio config (o lançador só descobre os filtros do repo exterior)
printf '#!/bin/sh\ntouch "%s/sent-sub"\ncat\n' "$T" >"$T/sub.sh"; chmod +x "$T/sub.sh"
IN="$T/inner"; OUT="$T/outer"; mkdir -p "$IN" "$OUT"
( cd "$IN" && git init -q && echo a >s.dat && echo '*.dat filter=evil' >.gitattributes && git add . && git -c user.email=a@b -c user.name=n commit -q -m i )
( cd "$OUT" && git init -q && echo a >f.txt && git add . && git -c user.email=a@b -c user.name=n commit -q -m o \
  && git -c protocol.file.allow=always submodule add -q "$IN" sub >/dev/null 2>&1 && git -c user.email=a@b -c user.name=n commit -q -m sub \
  && git -C sub config filter.evil.clean "$T/sub.sh" && echo b >sub/s.dat )   # mesmo tamanho: o git só corre o filtro quando o stat não decide
( cd "$OUT" && git status >/dev/null 2>&1 )
[ -e "$T/sent-sub" ] && ok "controlo: git status directo executa o filtro do submódulo" || bad "controlo submódulo inválido"
rm -f "$T/sent-sub"
for sub in "status --porcelain" "diff" "ls-files --modified"; do gr "$OUT" git $sub; [ "$GRC" = 0 ] && ok "git $sub corre num repo com submódulo" || bad "git $sub (rc=$GRC err='$GERR')"; done
[ ! -e "$T/sent-sub" ] && ok "diff.ignoreSubmodules=all: o filtro do submódulo não correu" || bad "filtro do submódulo correu"
echo cc >"$OUT/f.txt"
( cd "$OUT" && "$BASH_BIN" "$SCRIPT" --meaning open-on-failure -- git diff --quiet >"$T/o" 2>"$T/e" )
[ "$(<"$T/o")" = aberto ] && ok "alteração no repo exterior conta para o veredicto (diff --quiet falha: aberto)" || bad "exterior ignorado ('$(<"$T/o")')"
# --- Important 3: grafias legítimas restauradas (e valores fixos exactos)
for sub in "log -n 5" "log -n5" "log --since 2.days" "log --since=2.days --oneline" "log --max-count 3" "diff --numstat" "diff --no-ext-diff" "rev-parse --short HEAD" "status --porcelain=v1" "ls-files -z" "grep --count b HEAD" "grep -e b HEAD" "log -z --name-only -3"; do
  gr "$G" git $sub; [ "$GRC" = 0 ] && ok "git $sub aceite" || bad "git $sub (rc=$GRC err='$GERR')"
done
for sub in "status --porcelain=v3" "log -n abc" "log -n" "log --format=x" "log --pretty=oneline" "show --pretty=raw" "diff --ext-diff" "log --since" "rev-parse --short=x HEAD"; do
  gr "$G" git $sub; [ "$GRC" = 2 ] && ok "git $sub recusado" || bad "git $sub (rc=$GRC)"
done
for o in -sf -sfL -fLI; do
  PATH="$T/fakecurl:$PATH" run --meaning open-on-success --timeout 7 -- curl $o http://e.com
  [ "$RC" = 0 ] && [ "$(tr '\n' ' ' <"$T/curl-argv")" = "-q $o http://e.com -s -m 7 " ] && ok "curl $o aceite, argv intacto" || bad "curl $o (rc=$RC err='$ERR')"
done
PATH="$T/fakecurl:$PATH" run --meaning open-on-success --timeout 7 -- curl --connect-timeout 3 http://e.com
[ "$RC" = 0 ] && [ "$(tr '\n' ' ' <"$T/curl-argv")" = "-q --connect-timeout 3 http://e.com -s -m 7 " ] && ok "curl --connect-timeout N aceite" || bad "curl --connect-timeout (rc=$RC)"
for o in -sO -sfo -sm -sd -sfX; do run --meaning open-on-success -- curl $o http://e.com; recusado "curl cluster $o com letra fora da allowlist recusado"; done
run --meaning open-on-success -- curl --connect-timeout abc http://e.com; recusado "curl --connect-timeout não numérico recusado"
# git grep: distingue achou (0) de não achou (1); -O executa um pager arbitrário
( cd "$G" && "$BASH_BIN" "$SCRIPT" --meaning open-on-success -- git grep -q b HEAD >"$T/o" 2>"$T/e"; echo $? >"$T/rc" )
[ "$(<"$T/rc")" = 0 ] && [ "$(<"$T/o")" = aberto ] && ok "git grep -q <existe> HEAD: exit 0, aberto" || bad "git grep achou (rc=$(<"$T/rc") out='$(<"$T/o")' err='$(<"$T/e")')"
( cd "$G" && "$BASH_BIN" "$SCRIPT" --meaning open-on-failure -- git grep -q zzzznaoexiste HEAD >"$T/o" 2>"$T/e"; echo $? >"$T/rc" )
[ "$(<"$T/rc")" = 0 ] && [ "$(<"$T/o")" = aberto ] && ok "git grep -q <não existe> com open-on-failure: aberto (distingue de achou)" || bad "git grep não achou (rc=$(<"$T/rc") out='$(<"$T/o")')"
run --meaning open-on-success --timeout 3 -- curl "file://$T/existe"; esperar "curl só-leitura corre (file://)" aberto
# curl: os flags forçados chegam mesmo ao curl (curl falso no PATH regista o argv)
PATH="$T/fakecurl:$PATH" run --meaning open-on-success --timeout 7 -- curl -m 999 http://e.com
argv="$(tr '\n' ' ' <"$T/curl-argv")"
case "$argv" in "-q -m 999 http://e.com -s -m 7 ") ok "curl: -q primeiro e -s -m <timeout> no fim, a vencer o -m do chamador" ;; *) bad "curl argv: '$argv'" ;; esac
PATH="$T/fakecurl:$PATH" run --meaning open-on-success -- curl; esperar "curl sem argumentos não rebenta (arrays vazios sob bash 3.2)" aberto
for o in -o -O -T -d -F -K -w -X --output --remote-name --upload-file --data --json --libcurl --stderr --etag-save --config --outp -sS; do
  run --meaning open-on-success -- curl "$o" x http://e.com; recusado "curl $o fora da allowlist"
done
run --meaning open-on-success -- curl -w '%output{x}' http://e.com; recusado "curl -w %output recusado"
run --meaning open-on-success -- curl -m abc http://e.com; recusado "curl -m não numérico recusado"


# Timeout e indeterminado: nos dois mecanismos (timeout do sistema e fallback perl)
mkdir -p "$T/so-timeout" "$T/so-perl"
ln -s "$(command -v timeout)" "$T/so-timeout/timeout"
ln -s "$(command -v perl)" "$T/so-perl/perl"
for IMPL in timeout perl; do
  export PENDENTES_PREDICATE_TIMEOUT_IMPL="$IMPL"
  if [ "$IMPL" = perl ]; then PD="$T/so-perl"; else PD="$T/so-timeout"; fi
  SECONDS=0
  run --meaning open-on-success --timeout 1 --project-root "$T" -- "$T/dorme.sh"
  esperar "[$IMPL] timeout esgotado: indeterminado" indeterminado
  [ "$SECONDS" -lt 5 ] && ok "[$IMPL] timeout cortou o comando (${SECONDS}s)" || bad "[$IMPL] timeout não cortou (${SECONDS}s)"
  run --meaning open-on-success -- test -e "$T/existe";    esperar "[$IMPL] respostas 0 -> aberto" aberto
  run --meaning open-on-success -- test -e "$T/nao-existe"; esperar "[$IMPL] respostas 1 -> fechado" fechado
  # PATH sem `test`: só o mecanismo de timeout (ou perl) é encontrável, o verbo não (127)
  PATH="$PD" run --meaning open-on-success -- test -e "$T/existe"
  esperar "[$IMPL] test inacessível (127): indeterminado, não fechado" indeterminado
  PATH="$PD" run --meaning open-on-failure -- test -e "$T/existe"
  esperar "[$IMPL] test inacessível com open-on-failure: indeterminado" indeterminado
  run --meaning open-on-success -- test -e a -z; esperar "[$IMPL] test com erro de sintaxe (exit 2): indeterminado" indeterminado
  run --meaning open-on-success -- grep -q x "$T/nao-existe"; esperar "[$IMPL] grep ficheiro em falta (exit 2): indeterminado" indeterminado
done
# Sem mecanismo nenhum: exit 3 (dependência ausente), nunca um veredicto
unset PENDENTES_PREDICATE_TIMEOUT_IMPL
mkdir -p "$T/vazio"
PENDENTES_PREDICATE_TIMEOUT_IMPL=perl PATH="$T/vazio" run --meaning open-on-success -- test -e "$T/existe"
[ "$RC" = 3 ] && [ -z "$OUT" ] && [ -n "$ERR" ] && ok "sem perl (fallback forçado): exit 3 e nota em stderr" || bad "sem perl (rc=$RC out='$OUT')"

# .sh dentro do projecto
run --meaning open-on-success --project-root "$T/proj" -- "$T/proj/scripts/ok.sh"; esperar ".sh dentro do projecto corre" aberto
run --meaning open-on-success --project-root "$T/proj" -- "$T/fora.sh";             recusado ".sh fora do projecto recusado"
run --meaning open-on-success -- "$T/proj/scripts/ok.sh";                          recusado ".sh sem --project-root recusado (falha fechada)"
run --meaning open-on-success --project-root "$T/proj" -- "$T/proj/scripts/../../fora.sh"; recusado ".sh com .. recusado"
run --meaning open-on-success --project-root "$T/proj" -- "$T/proj/scripts/nx.sh";  recusado ".sh não executável recusado"
run --meaning open-on-success --project-root "$T/proj" -- "$T/proj/scripts/ln.sh";  recusado ".sh symlink para fora recusado"
run --meaning open-on-success --project-root "$T/proj" -- "$T/proj/scripts/nao.sh"; recusado ".sh inexistente recusado"
run --meaning open-on-success --project-root "$T/proj" -- "$T/proj/scripts";        recusado "directório recusado"
run --meaning open-on-success --project-root "$T/nao-existe" -- "$T/proj/scripts/ok.sh"; recusado "--project-root inexistente recusado"
( cd "$T/proj/scripts" && bash "$SCRIPT" --meaning open-on-success --project-root "$T/proj" -- ok.sh >"$T/o" 2>"$T/e"; echo $? >"$T/rc" )
[ "$(cat "$T/rc")" = 2 ] && ok ".sh sem barra (busca no PATH) recusado" || bad ".sh sem barra (rc=$(cat "$T/rc"))"

echo "$PASS ok, $FAIL falhas"
[ "$FAIL" = 0 ]
