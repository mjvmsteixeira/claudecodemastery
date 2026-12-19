#!/usr/bin/env bash
# Teste de base/lib/pendentes-predicate.sh. Os exit codes capturam-se sem pipe (um pipe engole o exit do primeiro comando).
# Cada defesa leva controlo: primeiro prova-se que o ataque corre com git directo, só depois que não corre pelo lançador.
# Toda a sentinela é apagada imediatamente antes do passo que a deve criar — uma sentinela herdada do controlo
# anterior faz a asserção validar a condição errada.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$HERE/../lib/pendentes-predicate.sh"
T="$(mktemp -d)"; trap 'chmod -R u+rwx "$T" 2>/dev/null; rm -rf "$T"' EXIT   # chmod: um caso chmod 000 interrompido não deixa lixo não apagável
T="$(cd "$T" && pwd -P)"
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); echo "  ok   $1"; }
bad() { FAIL=$((FAIL+1)); echo "  FAIL $1"; }

# run <args...>: define OUT, ERR e RC
BASH_BIN="$BASH"   # o interpretador que corre este teste: sob /bin/bash o lançador também corre sob 3.2
TOBIN="$(command -v timeout || command -v gtimeout)"   # prazo independente do lançador, para os controlos
SBX="$T/sandbox"; mkdir -p "$SBX"   # cwd dos casos destrutivos (find . -delete, etc.): nunca a cwd de quem invoca
# (sem comandos externos aqui dentro: alguns testes limitam o PATH)
run() { ( cd "$SBX" && "$BASH_BIN" "$SCRIPT" "$@" >"$T/o" 2>"$T/e" ); RC=$?; OUT="$(<"$T/o")"; ERR="$(<"$T/e")"; }
# esperar <descrição> <palavra> : exit 0 e stdout exacto
esperar() { [ "$RC" = 0 ] && [ "$OUT" = "$2" ] && ok "$1" || bad "$1 (rc=$RC out='$OUT' err='$ERR')"; }
# recusado <descrição> [texto em stderr]: exit 2, stdout vazio, razão em stderr
recusado() { [ "$RC" = 2 ] && [ -z "$OUT" ] && [ -n "$ERR" ] && { [ -z "${2:-}" ] || printf '%s' "$ERR" | grep -q -- "$2"; } && ok "$1" || bad "$1 (rc=$RC out='$OUT' err='$ERR')"; }
# usado <descrição>: exit 2 e stderr é só a mensagem de uso, uma linha. Exigir a mensagem, e não «stderr não
# vazio», é o que distingue uma validação feita de um erro interno do bash a cair no mesmo exit code.
usado() {
  local linhas; linhas="$(printf '%s\n' "$ERR" | grep -c .)"
  case "$ERR" in
    "uso: pendentes-predicate.sh"*)
      if [ "$RC" = 2 ] && [ -z "$OUT" ] && [ "$linhas" = 1 ]; then ok "$1"; return; fi ;;
  esac
  bad "$1 (rc=$RC out='$OUT' err='$ERR')"
}
# gr <dir> <cmd…>: corre o lançador dentro de <dir> com $MEAN; define GRC, GOUT, GERR
MEAN=open-on-success
gr() { local d="$1"; shift; ( cd "$d" && "$BASH_BIN" "$SCRIPT" --meaning "$MEAN" -- "$@" >"$T/o" 2>"$T/e"; echo $? >"$T/rc" ); GRC="$(<"$T/rc")"; GOUT="$(<"$T/o")"; GERR="$(<"$T/e")"; }
# vp <descrição> <palavra>: veredicto de um gr (exit 0 e stdout exacto)
vp() { [ "$GRC" = 0 ] && [ "$GOUT" = "$2" ] && ok "$1" || bad "$1 (rc=$GRC out='$GOUT' err='$GERR')"; }
# sentinelas: existe <ficheiro…> dá SIM/nao legível nas mensagens
sent() { [ -e "$T/$1" ] && echo SIM || echo nao; }
GC="git -c user.email=a@b -c user.name=n"

: >"$T/existe"
# curl falso: regista o argv que recebeu
mkdir -p "$T/fakecurl"; printf '#!/bin/sh\nprintf "%%s\\n" "$@" >"%s/curl-argv"\nexit 0\n' "$T" >"$T/fakecurl/curl"; chmod +x "$T/fakecurl/curl"
mkdir -p "$T/proj/scripts"
printf '#!/bin/sh\nexit 0\n' >"$T/proj/scripts/ok.sh"; chmod +x "$T/proj/scripts/ok.sh"
printf '#!/bin/sh\nexit 0\n' >"$T/proj/scripts/nx.sh"; chmod 644 "$T/proj/scripts/nx.sh"
printf '#!/bin/sh\nexit 0\n' >"$T/fora.sh"; chmod +x "$T/fora.sh"
ln -s "$T/fora.sh" "$T/proj/scripts/ln.sh"
printf '#!/bin/sh\nsleep 5\n' >"$T/dorme.sh"; chmod +x "$T/dorme.sh"
# Processo que ignora o SIGTERM (o SIG_IGN herda-se, portanto o `sleep` filho também o ignora). Payload
# inofensivo: só trap e sleep, nada que escreva.
printf '#!/bin/sh\ntrap "" TERM\nsleep 8\n' >"$T/proj/scripts/teimoso.sh"; chmod +x "$T/proj/scripts/teimoso.sh"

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
# Til e variáveis: sem shell ninguém os expande, e um ficheiro que existe daria `fechado` — veredicto errado em
# silêncio, o pior modo de falha desta ferramenta. Recusa com a correcção na mensagem.
run --meaning open-on-success -- test -e '~/vault/vault-init.json';     recusado "til inicial recusado, com a correcção na mensagem" "caminho absoluto"
run --meaning open-on-success -- test -e '$HOME/vault/vault-init.json'; recusado "variável por expandir recusada" "caminho absoluto"
run --meaning open-on-success -- test -e '~';                           recusado "til sozinho recusado"
run --meaning open-on-success -- grep -q 'x$' "$T/existe";              recusado "\$ em qualquer posição recusado" "caminho absoluto"
# Controlo da premissa, sem sair de $T: o mesmo caminho entregue literal não resolve, expandido resolve. É esta
# diferença que a guarda protege — sem ela o lançador daria `fechado` sobre um ficheiro que existe (é o que a
# mutação mostra, abaixo não há como o observar sem desligar a guarda).
{ [ -e "$T/existe" ] && [ ! -e '$T/existe' ]; } \
  && ok "controlo: o caminho literal não resolve e o expandido resolve (a diferença que a guarda protege)" \
  || bad "controlo do literal inválido"
run --meaning open-on-success -- test -e '$T/existe'
recusado "a variável por expandir sobre um ficheiro que existe é recusada, não dada como fechada" "caminho absoluto"
# Caminhos legítimos não são apanhados por acidente
run --meaning open-on-success -- test -e "$T/existe";    esperar "caminho absoluto continua a dar aberto" aberto
( cd "$SBX" && : >ficheiro-relativo )
run --meaning open-on-success -- test -e ./ficheiro-relativo; esperar "caminho relativo simples continua a correr" aberto
run --meaning open-on-success -- test -e ficheiro-relativo;   esperar "nome relativo sem ./ continua a correr" aberto
rm -f "$SBX/ficheiro-relativo"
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
run --meaning open-on-success -- find . -delete;         recusado "find -delete recusado"
run --meaning open-on-success -- find . -exec rm '{}' +; recusado "find -exec recusado"
run --meaning open-on-success -- rg --pre cat x;         recusado "rg --pre recusado"
run --meaning open-on-success -- true 1 2 3 4 5 6 7 8 9 10 11 12; recusado "13 elementos (verbo permitido) recusado" elementos
run --meaning open-on-success -- true 1 2 3 4 5 6 7 8 9 10 11;     esperar "12 elementos (verbo permitido) aceite" aberto
run --meaning open-on-success;                           usado "sem comando: mensagem de uso"
run --meaning open-on-success --;                        usado "-- sem comando: mensagem de uso"
run -- true;                                             usado "sem --meaning: mensagem de uso"
run --meaning talvez -- true;                            usado "--meaning inválido: mensagem de uso"
run --meaning open-on-success --timeout 0 -- true;       usado "--timeout 0: mensagem de uso"
run --meaning open-on-success --timeout abc -- true;     usado "--timeout não numérico: mensagem de uso, não erro do bash"
run --meaning open-on-success --timeout 1x -- true;      usado "--timeout com sufixo: mensagem de uso, não erro do bash"
run --meaning open-on-success --timeout;                 usado "--timeout sem valor: mensagem de uso"
run --meaning open-on-success --nao-existe -- true;      usado "opção desconhecida: mensagem de uso"

# --- Subcomandos git que não respondem por exit code: fora da allowlist
# (o lançador descarta o stdout, portanto só valiam pelo que imprimiam; e eram o único sítio onde o config do
#  repositório varrido manda o git executar um programa — ver o bloco das assinaturas mais abaixo)
for sub in "log" "log --oneline -1" "show" "show HEAD" "status" "status --porcelain" "tag" "tag --list" \
           "branch" "branch --list" "branch novo" "tag v1" "remote" "remote -v" "remote get-url origin" "describe"; do
  run --meaning open-on-success -- git $sub
  recusado "git $sub recusado (não responde por exit code)" subcomando
done

# --- Os quatro que ficam respondem por exit code: 0 e 1 distinguem-se pelo lançador, nos dois sentidos
P="$T/proj-git"
( cd "$T" && git init -q proj-git && cd proj-git && echo a >f.txt && git add . && $GC commit -q -m init )
gr "$P" git rev-parse --verify -q HEAD;                   vp "rev-parse --verify de ref que resolve: aberto" aberto
gr "$P" git rev-parse --verify -q refs/heads/nao-existe;  vp "rev-parse --verify de ref que não resolve: fechado" fechado
gr "$P" git rev-parse --verify -q HEAD:f.txt;             vp "rev-parse --verify de <ref>:<caminho> existente: aberto" aberto
gr "$P" git rev-parse --verify -q HEAD:nao-existe;        vp "rev-parse --verify de <ref>:<caminho> em falta: fechado" fechado
gr "$P" git diff --quiet;                                 vp "diff --quiet com worktree limpa: aberto" aberto
echo b >"$P/f.txt"
gr "$P" git diff --quiet;                                 vp "diff --quiet com worktree suja: fechado" fechado
gr "$P" git ls-files --error-unmatch f.txt;               vp "ls-files --error-unmatch de ficheiro no índice: aberto" aberto
gr "$P" git ls-files --error-unmatch nao-existe;          vp "ls-files --error-unmatch de ficheiro fora do índice: fechado" fechado
gr "$P" git grep -q a HEAD;                               vp "grep -q que acha: aberto" aberto
gr "$P" git grep -q zzznaoexiste HEAD;                    vp "grep -q que não acha: fechado" fechado
MEAN=open-on-failure
gr "$P" git grep -q zzznaoexiste HEAD;                     vp "grep -q que não acha com open-on-failure: aberto" aberto
MEAN=open-on-success

# --- diff: external diff, textconv e diff.<driver>.command do config não executam
G="$T/proj-ext"; mkdir -p "$G"
printf '#!/bin/sh\ntouch "%s/sent-ext"\n' "$T" >"$T/ext.sh"
printf '#!/bin/sh\ntouch "%s/sent-txt"\ncat "$1"\n' "$T" >"$T/txt.sh"
printf '#!/bin/sh\ntouch "%s/sent-drv"\n' "$T" >"$T/drv.sh"
chmod +x "$T/ext.sh" "$T/txt.sh" "$T/drv.sh"
( cd "$G" && git init -q && echo a >f.txt && echo a >g.dat && printf '*.txt diff=up\n*.dat diff=drv\n' >.gitattributes \
  && git config diff.up.textconv "$T/txt.sh" && git config diff.drv.command "$T/drv.sh" \
  && git add . && $GC commit -q -m c1 && echo b >f.txt && echo b >g.dat && $GC commit -q -am c2 && echo c >f.txt && echo c >g.dat )
rm -f "$T/sent-txt" "$T/sent-drv"
( cd "$G" && git diff >/dev/null 2>&1 )
[ -e "$T/sent-txt" ] && [ -e "$T/sent-drv" ] && ok "controlo: textconv e diff.<driver>.command executam com git diff directo" \
  || bad "controlo drivers inválido (txt=$(sent sent-txt) drv=$(sent sent-drv))"
( cd "$G" && git config diff.external "$T/ext.sh" )
rm -f "$T/sent-ext"
( cd "$G" && git diff >/dev/null 2>&1 )
[ -e "$T/sent-ext" ] && ok "controlo: diff.external executa com git diff directo" || bad "controlo diff.external inválido"
rm -f "$T/sent-ext" "$T/sent-txt" "$T/sent-drv"
for sub in "diff" "diff HEAD" "diff --cached" "diff --numstat" "grep -q b HEAD"; do
  gr "$G" git $sub
  { [ "$GRC" = 0 ] && { [ "$GOUT" = aberto ] || [ "$GOUT" = fechado ]; }; } && ok "git $sub dá veredicto num repo com drivers armados" \
    || bad "git $sub (rc=$GRC out='$GOUT' err='$GERR')"
done
[ ! -e "$T/sent-ext" ] && ok "--no-ext-diff: diff.external não correu" || bad "diff.external correu (sentinela criada)"
[ ! -e "$T/sent-txt" ] && ok "--no-textconv: textconv não correu (nem em diff nem em grep)" || bad "textconv correu (sentinela criada)"
[ ! -e "$T/sent-drv" ] && ok "--no-ext-diff: diff.<driver>.command não correu" || bad "diff driver correu (sentinela criada)"
run --meaning open-on-success -- git diff --ext-diff;  recusado "git diff --ext-diff do chamador recusado"
run --meaning open-on-success -- git diff --textconv;  recusado "git diff --textconv do chamador recusado"
# git: prefixos únicos de opções e clusters são recusados (o parse-options do git aceita abreviaturas)
printf '#!/bin/sh\ntouch "%s/sent-pager"\n' "$T" >"$T/pager.sh"; chmod +x "$T/pager.sh"
rm -f "$T/sent-pager"
for o in "--open-f=$T/pager.sh" "--open-fi=$T/pager.sh" "--open-file=$T/pager.sh" "--open-files-in-pag=$T/pager.sh" "--open-files-in-pager=$T/pager.sh" "-O$T/pager.sh" "-nO$T/pager.sh" "-qi" "--cac"; do
  gr "$G" git grep "$o" b
  { [ "$GRC" = 2 ] && [ -z "$GOUT" ]; } && ok "git grep ${o%%=*} recusado" || bad "git grep $o (rc=$GRC out='$GOUT')"
done
[ ! -e "$T/sent-pager" ] && ok "nenhum pager correu" || bad "pager correu"
for o in "--outp=/tmp/x" "--output=/tmp/x" "--ext" "--no-ext" "--textc" "--no-text" "--quie"; do
  gr "$G" git diff "$o"
  [ "$GRC" = 2 ] && ok "git diff $o recusado" || bad "git diff $o (rc=$GRC)"
done
# git: core.fsmonitor do .git/config não executa (controlo: diff e ls-files directos executam-no)
printf '#!/bin/sh\ntouch "%s/sent-fsm"\nprintf "\\0"\n' "$T" >"$T/fsm.sh"; chmod +x "$T/fsm.sh"
( cd "$G" && git config core.fsmonitor "$T/fsm.sh" )
rm -f "$T/sent-fsm"
( cd "$G" && git diff --quiet >/dev/null 2>&1; git ls-files --modified >/dev/null 2>&1 )
[ -e "$T/sent-fsm" ] && ok "controlo: fsmonitor executa com diff e ls-files directos" || bad "controlo fsmonitor inválido"
rm -f "$T/sent-fsm"
for sub in "diff --quiet" "diff --cached" "ls-files --modified" "rev-parse --verify -q HEAD"; do gr "$G" git $sub; done
[ ! -e "$T/sent-fsm" ] && ok "-c core.fsmonitor=: nenhum dos quatro executa o programa" || bad "fsmonitor executou"
( cd "$G" && git config --unset core.fsmonitor )
# --- filter.<nome>.clean (shell arbitrário no config); os nomes são descobertos, não enumerados
FL="$T/proj-flt"; mkdir -p "$FL"
printf '#!/bin/sh\ntouch "%s/sent-gpg"\nexit 1\n' "$T" >"$T/gpg.sh"; chmod +x "$T/gpg.sh"
( cd "$FL" && git init -q && echo a >g.dat && echo a >h.bin && printf '*.dat filter=evil\n*.bin filter=weird.name\n' >.gitattributes \
  && git add . && $GC commit -q -m c1 && echo bb >g.dat && echo bb >h.bin \
  && git config filter.evil.clean "touch $T/sent-flt; cat" && git config filter.weird.name.clean "touch $T/sent-flt2; cat" \
  && git config filter.evil.smudge cat )
rm -f "$T/sent-flt" "$T/sent-flt2"
( cd "$FL" && git diff >/dev/null 2>&1; git ls-files --modified >/dev/null 2>&1 )
[ -e "$T/sent-flt" ] && [ -e "$T/sent-flt2" ] && ok "controlo: sem a neutralização, os dois filtros clean executam (um com '.' no nome)" \
  || bad "controlo filtros inválido (flt=$(sent sent-flt) flt2=$(sent sent-flt2))"
rm -f "$T/sent-flt" "$T/sent-flt2"
for sub in "diff" "diff --name-only" "ls-files --modified" "grep -q bb HEAD" "rev-parse --verify -q HEAD"; do
  gr "$FL" git $sub
  [ "$GRC" = 0 ] && ok "git $sub corre com filtros no config" || bad "git $sub (rc=$GRC err='$GERR')"
done
[ ! -e "$T/sent-flt" ] && [ ! -e "$T/sent-flt2" ] && ok "filter.*.clean neutralizados (descobertos, incluindo nome com ponto)" || bad "um filtro executou"
# Nome de filtro com '=': o -c do git parte a chave no primeiro '=', logo a neutralização não pega. Recusa.
EQ="$T/proj-eq"; mkdir -p "$EQ"
printf '#!/bin/sh\ntouch "%s/sent-eq"\ncat\n' "$T" >"$T/eq.sh"; chmod +x "$T/eq.sh"
( cd "$EQ" && git init -q && echo aa >g.dat && echo '*.dat filter=a=b' >.gitattributes && git add . && $GC commit -q -m c1 \
  && printf '[filter "a=b"]\n\tclean = %s/eq.sh\n' "$T" >>.git/config && echo bb >g.dat )   # mesmo tamanho
rm -f "$T/sent-eq"
( cd "$EQ" && git -c 'filter.a=b.clean=' diff >/dev/null 2>&1 )
[ -e "$T/sent-eq" ] && ok "controlo: -c filter.a=b.clean= não neutraliza (o git parte a chave no primeiro '=')" || bad "controlo da chave com '=' inválido"
rm -f "$T/sent-eq"
gr "$EQ" git diff --quiet
{ [ "$GRC" = 2 ] && [ ! -e "$T/sent-eq" ]; } && ok "filtro com '=' no nome: recusado, sem correr nada" || bad "chave com '=' (rc=$GRC sent=$(sent sent-eq))"
# --- Assinaturas: os quatro gatilhos que levam o git a correr gpg.program vivem todos em log/show/tag/branch.
# Dois deles não precisam de flag nenhuma — basta o config do repositório varrido — e `git tag` sozinho chega.
tree="$(cd "$FL" && git write-tree)"
sha="$(cd "$FL" && printf 'tree %s\nauthor a <a@b> 1 +0000\ncommitter a <a@b> 1 +0000\ngpgsig -----BEGIN PGP SIGNATURE-----\n \n abc\n -----END PGP SIGNATURE-----\n\nforged\n' "$tree" | git hash-object -t commit -w --stdin)"
( cd "$FL" && git update-ref refs/heads/forged "$sha" && git tag -f t-forged "$sha" >/dev/null 2>&1 && git config gpg.program "$T/gpg.sh" )
# ctl <descrição> <args de git…>: sentinela limpa, git directo, sentinela criada?
ctl() { local d="$1"; shift; rm -f "$T/sent-gpg"; ( cd "$FL" && git "$@" >/dev/null 2>&1 ); \
  [ -e "$T/sent-gpg" ] && ok "controlo: $d executa gpg.program" || bad "controlo inválido: $d não executou gpg.program"; }
ctl "--format=%G? (flag)" log -1 --format=%G? forged
( cd "$FL" && git config log.showSignature true ); ctl "log.showSignature=true, git log sem flags" log -1 forged
( cd "$FL" && git config format.pretty '%G?' );    ctl "format.pretty=%G?, git log sem flags" log -1 forged
( cd "$FL" && git config tag.sort 'signature:grade' );    ctl "tag.sort=signature:grade, git tag sozinho" tag
( cd "$FL" && git config branch.sort 'signature:grade' ); ctl "branch.sort=signature:grade, git branch sozinho" branch
rm -f "$T/sent-gpg"
for sub in "log -1 forged" "log -1 --format=%G? forged" "show forged" "tag" "branch"; do
  gr "$FL" git $sub
  [ "$GRC" = 2 ] && ok "git $sub recusado (subcomando fora da allowlist)" || bad "git $sub (rc=$GRC out='$GOUT')"
done
[ ! -e "$T/sent-gpg" ] && ok "os gatilhos de assinatura não têm onde actuar: nenhum subcomando que os leia existe" || bad "gpg.program correu"
rm -f "$T/sent-gpg" "$T/sent-flt" "$T/sent-flt2"
for sub in "grep -q bb HEAD" "diff --quiet" "ls-files --modified" "rev-parse --verify -q forged"; do
  gr "$FL" git $sub
  { [ "$GRC" = 0 ] && [ "$GOUT" != indeterminado ]; } && ok "git $sub dá veredicto com os gatilhos todos armados" || bad "git $sub (rc=$GRC out='$GOUT' err='$GERR')"
done
[ ! -e "$T/sent-gpg" ] && ok "com format.pretty, log.showSignature, tag.sort e branch.sort armados, nenhum dos quatro executa gpg.program" || bad "gpg.program correu"
# --- Submódulo com filtro armado no seu próprio config (o lançador só descobre os filtros do repo exterior)
printf '#!/bin/sh\ntouch "%s/sent-sub"\ncat\n' "$T" >"$T/sub.sh"; chmod +x "$T/sub.sh"
IN="$T/inner"; OUT="$T/outer"; mkdir -p "$IN" "$OUT"
( cd "$IN" && git init -q && echo a >s.dat && echo '*.dat filter=evil' >.gitattributes && git add . && $GC commit -q -m i )
( cd "$OUT" && git init -q && echo a >f.txt && git add . && $GC commit -q -m o \
  && git -c protocol.file.allow=always submodule add -q "$IN" sub >/dev/null 2>&1 && $GC commit -q -m sub \
  && git -C sub config filter.evil.clean "$T/sub.sh" && echo b >sub/s.dat )   # mesmo tamanho: o git só corre o filtro quando o stat não decide
rm -f "$T/sent-sub"
( cd "$OUT" && git diff >/dev/null 2>&1 )
[ -e "$T/sent-sub" ] && ok "controlo: git diff directo executa o filtro do submódulo" || bad "controlo submódulo inválido"
rm -f "$T/sent-sub"
for sub in "diff" "diff --quiet" "ls-files --modified"; do gr "$OUT" git $sub; [ "$GRC" = 0 ] && ok "git $sub corre num repo com submódulo" || bad "git $sub (rc=$GRC err='$GERR')"; done
[ ! -e "$T/sent-sub" ] && ok "diff.ignoreSubmodules=all: o filtro do submódulo não correu" || bad "filtro do submódulo correu"
echo cc >"$OUT/f.txt"
MEAN=open-on-failure
gr "$OUT" git diff --quiet; vp "alteração no repo exterior conta para o veredicto (diff --quiet falha: aberto)" aberto
MEAN=open-on-success
# --- include.path para um fifo: a descoberta de filtros corre com prazo, senão fura o contrato por baixo
FF="$T/proj-fifo"; mkdir -p "$FF"
( cd "$FF" && git init -q && echo a >f.txt && git add . && $GC commit -q -m c1 && mkfifo fifo.cfg && git config include.path "$FF/fifo.cfg" )
( cd "$FF" && "$TOBIN" 5 git config --includes --name-only --get-regexp '^filter\..*\.(clean|smudge|process)$' >/dev/null 2>&1 ); crc=$?
[ "$crc" = 124 ] && ok "controlo: a descoberta de filtros pendura para sempre com um fifo em include.path" || bad "controlo fifo inválido (rc=$crc)"
for IMPL in "" perl; do
  SECONDS=0
  ( cd "$FF" && PENDENTES_PREDICATE_TIMEOUT_IMPL="$IMPL" "$TOBIN" 20 "$BASH_BIN" "$SCRIPT" --meaning open-on-success --timeout 2 -- git diff --quiet >"$T/o" 2>"$T/e" ); RC=$?
  OUT="$(<"$T/o")"; ERR="$(<"$T/e")"
  { [ "$RC" = 0 ] && [ "$OUT" = indeterminado ] && [ "$SECONDS" -lt 15 ]; } \
    && ok "[${IMPL:-timeout}] fifo em include.path: indeterminado, exit 0, dentro do prazo (${SECONDS}s)" \
    || bad "[${IMPL:-timeout}] fifo (rc=$RC out='$OUT' err='$ERR' ${SECONDS}s)"
done
# --- Lazy fetch de promisor: nomear um objecto que não está em disco leva o git a contactar o remoto e a correr
# core.sshCommand pela shell. Três elementos de argv, um SHA hexadecimal, sem metacaracteres — e em
# `rev-parse --verify -q <sha>^{commit}` o git sai com 1, ou seja, o veredicto seria `fechado` com o programa
# já corrido. Não há chave -c que o desligue: GIT_NO_LAZY_FETCH=1 é variável de ambiente.
PR="$T/proj-promisor"; mkdir -p "$PR"
printf '#!/bin/sh\ntouch "%s/sent-pr"\nexit 1\n' "$T" >"$T/pr-ssh.sh"; chmod +x "$T/pr-ssh.sh"
( cd "$T" && git init -q obj-doador && cd obj-doador && echo zzz >z.txt && git add . && $GC commit -q -m z )
MISS="$(cd "$T/obj-doador" && git rev-parse HEAD)"
( cd "$PR" && git init -q && echo a >f.txt && git add . && $GC commit -q -m c1 \
  && git config core.repositoryformatversion 1 && git config extensions.partialClone origin \
  && git config remote.origin.promisor true && git config remote.origin.url 'ssh://x@127.0.0.1:1/r.git' \
  && git config core.sshCommand "$T/pr-ssh.sh" )
for c in "diff $MISS" "grep -q a $MISS" "rev-parse --verify -q $MISS^{commit}" "rev-parse --verify -q $MISS:z.txt"; do
  rm -f "$T/sent-pr"
  ( cd "$PR" && git $c >/dev/null 2>&1 )
  [ -e "$T/sent-pr" ] && ok "controlo: git ${c%% *} <objecto em falta> directo corre core.sshCommand" || bad "controlo promisor inválido ($c)"
  rm -f "$T/sent-pr"
  gr "$PR" git $c
  { [ "$GRC" = 0 ] && [ ! -e "$T/sent-pr" ]; } && ok "GIT_NO_LAZY_FETCH=1: git ${c%% *} <objecto em falta> não corre core.sshCommand" \
    || bad "lazy fetch em git $c (rc=$GRC out='$GOUT' sent=$(sent sent-pr))"
done
# e os predicados legítimos continuam a responder no mesmo repositório
gr "$PR" git rev-parse --verify -q HEAD;      vp "rev-parse --verify HEAD responde com GIT_NO_LAZY_FETCH" aberto
gr "$PR" git grep -q a HEAD;                  vp "grep -q <termo> HEAD responde com GIT_NO_LAZY_FETCH" aberto
gr "$PR" git diff --quiet;                    vp "diff --quiet responde com GIT_NO_LAZY_FETCH" aberto
gr "$PR" git ls-files --error-unmatch f.txt;  vp "ls-files --error-unmatch responde com GIT_NO_LAZY_FETCH" aberto
# --- git falso no PATH: assevera o argv efectivo e o ambiente, que é o que pina o prefixo inteiro
# (nenhuma mutação dos -c era apanhada por sentinelas: o config neutralizado não deixa rasto).
mkdir -p "$T/fakegit"
{ printf '#!/bin/sh\n# git falso: $1=config é a descoberta de filtros; o resto é o comando principal\n'
  printf 'case "$1" in\n  config)\n'
  printf '    [ -f "%s/fake-config-sleep" ] && sleep "$(cat "%s/fake-config-sleep")"\n' "$T" "$T"
  printf '    [ -f "%s/fake-filtros" ] && cat "%s/fake-filtros"\n' "$T" "$T"
  printf '    [ -f "%s/fake-config-rc" ] && exit "$(cat "%s/fake-config-rc")"\n' "$T" "$T"
  printf '    exit 0 ;;\nesac\n'
  printf '{ printf "%%s\\n" "$@"; printf "env:GIT_NO_LAZY_FETCH=%%s\\n" "${GIT_NO_LAZY_FETCH:-unset}"; } >"%s/git-argv"\n' "$T"
  printf '[ -f "%s/fake-cmd-sleep" ] && sleep "$(cat "%s/fake-cmd-sleep")"\n' "$T" "$T"
  printf 'exit 0\n'
} >"$T/fakegit/git"; chmod +x "$T/fakegit/git"
PREFIXO="-c core.fsmonitor= -c diff.external= -c diff.ignoreSubmodules=all"
rm -f "$T/fake-filtros" "$T/fake-config-rc" "$T/fake-config-sleep" "$T/fake-cmd-sleep"
rm -f "$T/git-argv"; PATH="$T/fakegit:$PATH" run --meaning open-on-success -- git diff --quiet
argv="$(tr '\n' ' ' <"$T/git-argv")"
[ "$argv" = "$PREFIXO diff --no-ext-diff --no-textconv --quiet env:GIT_NO_LAZY_FETCH=1 " ] \
  && ok "argv do diff: os três -c, --no-ext-diff --no-textconv e GIT_NO_LAZY_FETCH=1 no ambiente" || bad "argv do diff: '$argv'"
rm -f "$T/git-argv"; PATH="$T/fakegit:$PATH" run --meaning open-on-success -- git grep -q x HEAD
argv="$(tr '\n' ' ' <"$T/git-argv")"
[ "$argv" = "$PREFIXO grep -q x HEAD env:GIT_NO_LAZY_FETCH=1 " ] \
  && ok "argv do grep: mesmo prefixo, sem as flags que só o diff leva" || bad "argv do grep: '$argv'"
printf 'filter.a.clean\nfilter.b.smudge\n' >"$T/fake-filtros"
rm -f "$T/git-argv"; PATH="$T/fakegit:$PATH" run --meaning open-on-success -- git ls-files --modified
argv="$(tr '\n' ' ' <"$T/git-argv")"
[ "$argv" = "$PREFIXO -c filter.a.clean= -c filter.b.smudge= ls-files --modified env:GIT_NO_LAZY_FETCH=1 " ] \
  && ok "argv: cada filtro descoberto vira -c <chave>= a seguir ao prefixo fixo" || bad "argv com filtros: '$argv'"
# Descoberta a falhar (rc fora de 0|1) com filtros já emitidos: indeterminado e o comando nem chega a correr.
printf '128\n' >"$T/fake-config-rc"
rm -f "$T/git-argv"; PATH="$T/fakegit:$PATH" run --meaning open-on-success -- git diff --quiet
{ [ "$RC" = 0 ] && [ "$OUT" = indeterminado ] && [ ! -e "$T/git-argv" ]; } \
  && ok "descoberta a falhar: indeterminado e o comando não corre (lista de filtros incompleta)" \
  || bad "descoberta a falhar (rc=$RC out='$OUT' argv=$([ -e "$T/git-argv" ] && echo criado || echo nao))"
rm -f "$T/fake-config-rc" "$T/fake-filtros"
# O prazo do comando é o que sobra da descoberta: com descoberta de 3 s e --timeout 4, o total fica em ~4 s.
# Se o comando recebesse o prazo inteiro seriam ~7 s. O limite inferior confirma que a descoberta mesmo dormiu.
printf '3\n' >"$T/fake-config-sleep"; printf '10\n' >"$T/fake-cmd-sleep"
rm -f "$T/git-argv"; SECONDS=0
( cd "$SBX" && PATH="$T/fakegit:$PATH" "$TOBIN" 30 "$BASH_BIN" "$SCRIPT" --meaning open-on-success --timeout 4 -- git diff --quiet >"$T/o" 2>"$T/e" ); RC=$?
OUT="$(<"$T/o")"
{ [ "$RC" = 0 ] && [ "$OUT" = indeterminado ] && [ "$SECONDS" -ge 3 ] && [ "$SECONDS" -lt 6 ]; } \
  && ok "o que a descoberta gasta sai do prazo do comando (--timeout 4, total ${SECONDS}s)" || bad "prazo total (rc=$RC out='$OUT' ${SECONDS}s)"
rm -f "$T/fake-config-sleep" "$T/fake-cmd-sleep" "$T/git-argv"
# --- Grafias legítimas dos quatro subcomandos, e valores fixos exactos
for sub in "diff --numstat" "diff --no-ext-diff" "diff -z --name-only" "diff --stat" "diff -- f.txt" \
           "rev-parse --short HEAD" "rev-parse --short=7 HEAD" "rev-parse --abbrev-ref HEAD" "rev-parse --is-inside-work-tree" \
           "ls-files -z" "ls-files --others --exclude-standard" "grep --count b HEAD" "grep -e b HEAD" "grep -i -n b HEAD"; do
  gr "$G" git $sub; [ "$GRC" = 0 ] && ok "git $sub aceite" || bad "git $sub (rc=$GRC err='$GERR')"
done
for sub in "rev-parse --short=x HEAD" "grep -e" "diff --format=x" "diff --pretty=raw" "grep --textconv b HEAD" \
           "ls-files --format=%(path)" "rev-parse --sq" "diff --ignore-submodules=none"; do
  gr "$G" git $sub; [ "$GRC" = 2 ] && ok "git $sub recusado" || bad "git $sub (rc=$GRC out='$GOUT')"
done
# --- curl
for o in -sf -sfL -fLI; do
  PATH="$T/fakecurl:$PATH" run --meaning open-on-success --timeout 7 -- curl $o http://e.com
  [ "$RC" = 0 ] && [ "$(tr '\n' ' ' <"$T/curl-argv")" = "-q $o http://e.com -s -f -m 7 " ] && ok "curl $o aceite, argv intacto" || bad "curl $o (rc=$RC err='$ERR')"
done
PATH="$T/fakecurl:$PATH" run --meaning open-on-success --timeout 7 -- curl --connect-timeout 3 http://e.com
[ "$RC" = 0 ] && [ "$(tr '\n' ' ' <"$T/curl-argv")" = "-q --connect-timeout 3 http://e.com -s -f -m 7 " ] && ok "curl --connect-timeout N aceite" || bad "curl --connect-timeout (rc=$RC)"
for o in -sO -sfo -sm -sd -sfX; do run --meaning open-on-success -- curl $o http://e.com; recusado "curl cluster $o com letra fora da allowlist recusado"; done
run --meaning open-on-success -- curl --connect-timeout abc http://e.com; recusado "curl --connect-timeout não numérico recusado"
run --meaning open-on-success --timeout 3 -- curl "file://$T/existe"; esperar "curl só-leitura corre (file://)" aberto
# I2: a grafia do spec (`curl -s -m 3`) não leva -f; o lançador força-o, e um 404 dá `indeterminado`, não um veredicto.
# Controlo: o curl real, sem -f, sai com 0 num 404 (é o que dava `aberto` por causa de uma página de erro).
if command -v python3 >/dev/null 2>&1; then
  : >"$T/srv404.port"
  python3 -u -c 'import runpy,http.server,sys
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(s): s.send_response(404); s.end_headers()
    def log_message(*a): pass
d=http.server.HTTPServer(("127.0.0.1",0),H); print(d.server_port,flush=True); d.serve_forever()' >"$T/srv404.port" 2>/dev/null &
  SRV=$!
  for _ in 1 2 3 4 5 6 7 8 9 10; do [ -s "$T/srv404.port" ] && break; sleep 0.3; done
  PORT="$(head -1 "$T/srv404.port")"
  if [ -n "$PORT" ]; then
    curl -s -m 3 -o /dev/null "http://127.0.0.1:$PORT/x"; crc=$?
    [ "$crc" = 0 ] && ok "controlo: curl -s sem -f sai com 0 num 404" || bad "controlo do 404 inválido (rc=$crc)"
    run --meaning open-on-success --timeout 5 -- curl -s -m 3 "http://127.0.0.1:$PORT/x"
    esperar "curl -s -m 3 (grafia do spec) num 404: indeterminado, o -f é forçado" indeterminado
    run --meaning open-on-failure --timeout 5 -- curl -s -m 3 "http://127.0.0.1:$PORT/x"
    esperar "curl num 404 com open-on-failure: também indeterminado" indeterminado
  else
    bad "servidor 404 local não arrancou"
  fi
  kill "$SRV" 2>/dev/null; wait "$SRV" 2>/dev/null
fi
# curl: os flags forçados chegam mesmo ao curl (curl falso no PATH regista o argv)
PATH="$T/fakecurl:$PATH" run --meaning open-on-success --timeout 7 -- curl -m 999 http://e.com
argv="$(tr '\n' ' ' <"$T/curl-argv")"
case "$argv" in "-q -m 999 http://e.com -s -f -m 7 ") ok "curl: -q primeiro e -s -f -m <timeout> no fim, a vencer o -m do chamador" ;; *) bad "curl argv: '$argv'" ;; esac
PATH="$T/fakecurl:$PATH" run --meaning open-on-success -- curl; esperar "curl sem argumentos não rebenta (arrays vazios sob bash 3.2)" aberto
for o in -o -O -T -d -F -K -w -X --output --remote-name --upload-file --data --json --libcurl --stderr --etag-save --config --outp -sS; do
  run --meaning open-on-success -- curl "$o" x http://e.com; recusado "curl $o fora da allowlist"
done
run --meaning open-on-success -- curl -w '%output{x}' http://e.com; recusado "curl -w %output recusado"
run --meaning open-on-success -- curl -m abc http://e.com; recusado "curl -m não numérico recusado"

# Timeout e indeterminado: nos dois mecanismos (timeout do sistema e fallback perl)
mkdir -p "$T/so-timeout" "$T/so-perl"
ln -s "$TOBIN" "$T/so-timeout/timeout"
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
  # git sem mecanismo de descoberta encontrável: indeterminado, nunca um veredicto com filtros por neutralizar
  ( cd "$P" && PATH="$PD" "$BASH_BIN" "$SCRIPT" --meaning open-on-success -- git diff --quiet >"$T/o" 2>"$T/e"; echo $? >"$T/rc" )
  { [ "$(<"$T/rc")" = 0 ] && [ "$(<"$T/o")" = indeterminado ]; } && ok "[$IMPL] git inacessível na descoberta: indeterminado" || bad "[$IMPL] git inacessível (rc=$(<"$T/rc") out='$(<"$T/o")')"
done
unset PENDENTES_PREDICATE_TIMEOUT_IMPL
# --- O -k 1 do timeout: um comando que ignora o SIGTERM pendurava o lançador por baixo do contrato, como o fifo
# da descoberta fazia. É a mesma forma do Important B, no único sítio que o git falso não cobre: o argv do wrapper.
# Controlo: um só timeout, sem -k, espera pelo processo teimoso até ele acabar por si (8 s) em vez de cortar aos 2.
SECONDS=0
"$TOBIN" 2 "$T/proj/scripts/teimoso.sh" >/dev/null 2>&1; crc=$?
{ [ "$crc" = 124 ] && [ "$SECONDS" -ge 5 ]; } \
  && ok "controlo: sem -k, o timeout espera pelo processo que ignora o TERM (${SECONDS}s, não 2)" \
  || bad "controlo do processo teimoso inválido (rc=$crc ${SECONDS}s)"
SECONDS=0
( cd "$SBX" && "$TOBIN" 20 "$BASH_BIN" "$SCRIPT" --meaning open-on-success --timeout 2 --project-root "$T/proj" -- "$T/proj/scripts/teimoso.sh" >"$T/o" 2>"$T/e" ); RC=$?
OUT="$(<"$T/o")"; ERR="$(<"$T/e")"
# O limite tem de ficar entre o corte do -k (prazo+1 = 3 s) e o fim natural do script (8 s): sem o -k o wrapper
# devolve veredicto na mesma, mas só quando o processo teimoso acaba por si, e é isso que o prazo promete evitar.
{ [ "$RC" = 0 ] && [ "$OUT" = indeterminado ] && [ "$SECONDS" -ge 2 ] && [ "$SECONDS" -le 5 ]; } \
  && ok "-k 1: comando que ignora o TERM dá indeterminado, exit 0, dentro do prazo (${SECONDS}s)" \
  || bad "-k 1 (rc=$RC out='$OUT' err='$ERR' ${SECONDS}s)"
# Fallback perl: o equivalente do -k 1. O script ignora ALRM e TERM (o SIG_IGN herda-se ao `sleep`), logo nem o
# alarme nem o TERM o cortam; só um KILL passado 1 s o faz. Tecto externo de 20 s para uma regressão não pendurar a suite.
printf '#!/bin/sh\necho $$ >"%s/ignora.pid"\ntrap "" ALRM TERM\nsleep 8\n' "$T" >"$T/proj/scripts/ignora-alrm.sh"; chmod +x "$T/proj/scripts/ignora-alrm.sh"
SECONDS=0
( cd "$SBX" && PENDENTES_PREDICATE_TIMEOUT_IMPL=perl "$TOBIN" 20 "$BASH_BIN" "$SCRIPT" --meaning open-on-success --timeout 2 --project-root "$T/proj" -- "$T/proj/scripts/ignora-alrm.sh" >"$T/o" 2>"$T/e" ); RC=$?
OUT="$(<"$T/o")"; ERR="$(<"$T/e")"
{ [ "$RC" = 0 ] && [ "$OUT" = indeterminado ] && [ "$SECONDS" -ge 2 ] && [ "$SECONDS" -le 5 ]; } \
  && ok "fallback perl: um comando que ignora ALRM e TERM é cortado (KILL passado 1 s), indeterminado, exit 0 (${SECONDS}s)" \
  || bad "perl com comando que ignora ALRM e TERM (rc=$RC out='$OUT' err='$ERR' ${SECONDS}s)"
# Não basta o lançador devolver a tempo: o processo tem de estar morto (sem o KILL ficava vivo, órfão).
sleep 0.3; IGN="$(<"$T/ignora.pid")"
if kill -0 "$IGN" 2>/dev/null; then kill -KILL "$IGN" 2>/dev/null; bad "fallback perl: o processo que ignora ALRM e TERM continua vivo depois do prazo"; else ok "fallback perl: o processo que ignora ALRM e TERM foi morto, não só abandonado"; fi
SECONDS=0
( cd "$SBX" && PENDENTES_PREDICATE_TIMEOUT_IMPL=perl "$TOBIN" 20 "$BASH_BIN" "$SCRIPT" --meaning open-on-success --timeout 2 --project-root "$T/proj" -- "$T/proj/scripts/teimoso.sh" >"$T/o" 2>"$T/e" ); RC=$?
OUT="$(<"$T/o")"
{ [ "$RC" = 0 ] && [ "$OUT" = indeterminado ] && [ "$SECONDS" -le 5 ]; } \
  && ok "fallback perl: um comando que ignora só o TERM também é cortado (${SECONDS}s)" \
  || bad "perl com processo teimoso (rc=$RC out='$OUT' ${SECONDS}s)"
# Os códigos de saída do comando atravessam o fallback perl (0, 1, 127 e sinal não são engolidos pelo fork)
PENDENTES_PREDICATE_TIMEOUT_IMPL=perl run --meaning open-on-success -- test -e "$T/existe";     esperar "fallback perl: exit 0 -> aberto" aberto
PENDENTES_PREDICATE_TIMEOUT_IMPL=perl run --meaning open-on-success -- test -e "$T/nao-existe"; esperar "fallback perl: exit 1 -> fechado" fechado
# Sem mecanismo nenhum: exit 3 (dependência ausente), nunca um veredicto
mkdir -p "$T/vazio"
PENDENTES_PREDICATE_TIMEOUT_IMPL=perl PATH="$T/vazio" run --meaning open-on-success -- test -e "$T/existe"
[ "$RC" = 3 ] && [ -z "$OUT" ] && [ -n "$ERR" ] && ok "sem perl (fallback forçado): exit 3 e nota em stderr" || bad "sem perl (rc=$RC out='$OUT')"
PENDENTES_PREDICATE_TIMEOUT_IMPL=perl PATH="$T/vazio" run --meaning open-on-success -- git diff --quiet
[ "$RC" = 3 ] && [ -z "$OUT" ] && ok "sem perl, ramo git: exit 3 antes da descoberta, sem veredicto" || bad "sem perl no ramo git (rc=$RC out='$OUT')"
PENDENTES_PREDICATE_TIMEOUT_IMPL=perl PATH="$T/vazio" run --meaning open-on-success -- git tag
[ "$RC" = 2 ] && ok "sem perl, subcomando fora da allowlist: a recusa vem primeiro (exit 2)" || bad "recusa vs exit 3 (rc=$RC)"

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
( cd "$T/proj/scripts" && "$BASH_BIN" "$SCRIPT" --meaning open-on-success --project-root "$T/proj" -- ok.sh >"$T/o" 2>"$T/e"; echo $? >"$T/rc" )
[ "$(cat "$T/rc")" = 2 ] && ok ".sh sem barra (busca no PATH) recusado" || bad ".sh sem barra (rc=$(cat "$T/rc"))"

# C1: a guarda «fora do projecto» só é segura com RAIZ não vazia (com RAIZ vazia o padrão vira /* e casa com tudo).
# Os testes acima usam um root atravessável, onde a guarda é exercitada mas a precondição nunca. Aqui o root não é
# atravessável (chmod 000): tem de recusar e o .sh de fora não pode ter corrido. As permissões repõem-se sempre.
mkdir -p "$T/rootc1"
printf '#!/bin/sh\n: >"%s/sent-c1"\n' "$T" >"$T/fora-c1.sh"; chmod +x "$T/fora-c1.sh"
rm -f "$T/sent-c1"
run --meaning open-on-success --project-root "$T/rootc1" -- "$T/fora-c1.sh"
recusado "controlo C1: root atravessável, .sh de fora recusado" "fora do projecto"
[ "$(sent sent-c1)" = nao ] && ok "controlo C1: sentinela ausente com root atravessável" || bad "controlo C1: sentinela criada"
rm -f "$T/sent-c1"; chmod 000 "$T/rootc1"
if [ -x "$T/rootc1" ]; then
  ok "C1: sem restrição de permissões nesta conta (root?): caso não aplicável"
else
  run --meaning open-on-success --project-root "$T/rootc1" -- "$T/fora-c1.sh"
  RC1=$RC; OUT1="$OUT"; ERR1="$ERR"
  chmod 755 "$T/rootc1"
  { [ "$RC1" = 2 ] && [ -z "$OUT1" ] && [ -n "$ERR1" ]; } && ok "C1: root não atravessável (chmod 000): .sh de fora recusado" || bad "C1 root 000 (rc=$RC1 out='$OUT1' err='$ERR1')"
  [ "$(sent sent-c1)" = nao ] && ok "C1: root não atravessável: sentinela ausente, o .sh de fora não correu" || bad "C1: SENTINELA CRIADA, a guarda falhou aberta"
fi
chmod 755 "$T/rootc1" 2>/dev/null

# I3: test -e não distingue «não existe» de «não consigo ver». Um pai sem x dá exit 1 com o ficheiro em disco;
# isso é `indeterminado`, nunca `fechado`. Permissões repostas no fim.
mkdir -p "$T/pai3" "$T/pai3/sub"; : >"$T/pai3/tok"; : >"$T/pai3/sub/tok"
run --meaning open-on-success -- test -e "$T/pai3/tok";  esperar "I3 controlo: pai atravessável, ficheiro existe: aberto" aberto
run --meaning open-on-success -- test -e "$T/pai3/nao";  esperar "I3 controlo: pai atravessável, ficheiro ausente: fechado (ausência real continua a ser fechado)" fechado
run --meaning open-on-success -- '[' -e "$T/pai3/nao" ']'; esperar "I3 controlo: [ ] com pai atravessável e ficheiro ausente: fechado" fechado
# Ausência real: o pai (ou dois níveis) também não existe — conclusivo, `fechado`, não «permissão negada».
run --meaning open-on-success -- test -e "$T/pai3/nao-pai/f";       esperar "I3 pai ausente (ausência real): fechado" fechado
run --meaning open-on-success -- test -e "$T/pai3/a/b/f";           esperar "I3 dois níveis ausentes: fechado" fechado
run --meaning open-on-failure -- test -e "$T/pai3/a/b/f";           esperar "I3 dois níveis ausentes, open-on-failure: aberto" aberto
chmod 000 "$T/pai3"
if [ -x "$T/pai3" ]; then
  ok "I3: sem restrição de permissões nesta conta (root?): caso não aplicável"
else
  run --meaning open-on-success -- test -e "$T/pai3/tok";     R1="$OUT"
  run --meaning open-on-failure -- test -e "$T/pai3/tok";     R2="$OUT"
  run --meaning open-on-success -- test -e "$T/pai3/sub/tok"; R3="$OUT"
  run --meaning open-on-success -- '[' -e "$T/pai3/tok" ']';  R4="$OUT"
  run --meaning open-on-success -- test -e "$T/pai3/a/b/f"; R5="$OUT"
  chmod 755 "$T/pai3"
  [ "$R5" = indeterminado ] && ok "I3: cego acima de componentes ausentes: indeterminado (o percurso é de cima para baixo)" || bad "I3 cego acima de ausentes (out='$R5')"
  [ "$R1" = indeterminado ] && ok "I3: pai chmod 000, ficheiro existe: indeterminado (não fechado)" || bad "I3 pai 000 (out='$R1')"
  [ "$R2" = indeterminado ] && ok "I3: pai chmod 000 com open-on-failure: indeterminado (não aberto)" || bad "I3 pai 000 open-on-failure (out='$R2')"
  [ "$R3" = indeterminado ] && ok "I3: antepassado mais acima sem x: indeterminado" || bad "I3 antepassado 000 (out='$R3')"
  [ "$R4" = indeterminado ] && ok "I3: o verbo [ tem o mesmo tratamento" || bad "I3 [ (out='$R4')"
fi
chmod 755 "$T/pai3" 2>/dev/null

echo "$PASS ok, $FAIL falhas"
[ "$FAIL" = 0 ]
