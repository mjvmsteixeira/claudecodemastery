#!/usr/bin/env bash
# Teste de base/hooks/session-start-pendentes.sh: HOME e ~/.claude/projects falsos em tmp, o hook corre no mesmo
# bash que a suite ($BASH). O ledger real do utilizador nunca é tocado.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BASE="$(cd "$HERE/.." && pwd)"
HOOK="$BASE/hooks/session-start-pendentes.sh"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
T="$(cd "$T" && pwd -P)"
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); echo "  ok   $1"; }
bad() { FAIL=$((FAIL+1)); echo "  FAIL $1"; }
enc() { printf '%s' "$1" | sed 's/[^A-Za-z0-9]/-/g'; }
export HOME="$T/home"; mkdir -p "$HOME"
export CLAUDE_PLUGIN_ROOT="$BASE"
unset PRUMO_PENDENTES_HOOK PRUMO_PENDENTES_HOOK_ORCAMENTO
LG() { "$BASH" "$BASE/lib/pendentes-ledger.sh" "$@"; }
itens() { local l; l="$(LG path --cwd "$1")"; if [ -f "$l" ]; then grep -c '^### p-' "$l" || true; else echo 0; fi; }
estado_linhas() { LG state --cwd "$1" 2>/dev/null | wc -l | tr -d ' '; }
# hook <cwd> [session_id] — payload no stdin; stdout em $T/out, stderr em $T/err, exit em $RC
hook() {
  printf '{"session_id":"%s","cwd":"%s","hook_event_name":"SessionStart"}' "${2:-}" "$1" | "$BASH" "$HOOK" >"$T/out" 2>"$T/err"; RC=$?
}
# ctx — o additionalContext do JSON em $T/out ("" se não for o JSON esperado)
ctx() { jq -r 'select(.hookSpecificOutput.hookEventName == "SessionStart") | .hookSpecificOutput.additionalContext' "$T/out" 2>/dev/null; }
linha() { echo "prumo-pendentes: $1 candidatos novos nesta varredura, $2 por triar no total — /prumo-pendentes"; }
# sessao <id> <texto> — transcrição velha com 2 mensagens e uma pendência identificável (texto distinto = item distinto)
sessao() {
  printf '{"type":"user","timestamp":"2026-12-01T10:00:00Z","message":{"content":"o %s ficou em aberto"}}\n{"type":"assistant","timestamp":"2026-12-01T10:00:00Z","message":{"content":[{"type":"text","text":"anotado"}]}}\n' "$2" > "$PD/$1.jsonl"
  touch -t 202001010000 "$PD/$1.jsonl"
}
# projecto <nome> <id:texto…> — cria o cwd e as transcrições (velhas, para não serem tidas por vivas)
projecto() {
  local n="$1"; shift; CW="$T/$n"; mkdir -p "$CW"
  PD="$HOME/.claude/projects/$(enc "$CW")"; mkdir -p "$PD"
  local f; for f in "$@"; do sessao "${f%%:*}" "${f#*:}"; done
}
# semfer <dir> <nome…> — PATH do utilizador sem os executáveis nomeados (o macOS traz jq e timeout em /usr/bin)
semfer() {
  local dir="$1"; shift; mkdir -p "$dir"; local d f n x
  local oldifs="$IFS"; IFS=:
  for d in $PATH; do for f in "$d"/*; do
    [ -x "$f" ] && [ ! -d "$f" ] || continue
    n="${f##*/}"; for x in "$@"; do [ "$n" = "$x" ] && continue 2; done
    ln -sf "$f" "$dir/$n" 2>/dev/null
  done; done
  IFS="$oldifs"
}

[ -x "$HOOK" ] && ok "o hook existe e é executável" || { bad "o hook não existe ou não é executável"; echo "$PASS ok, $FAIL falhas"; exit 1; }
jq -e '.hooks.SessionStart[] | .hooks[] | select(.command | test("session-start-pendentes")) | select(.async == true and (has("timeout") | not))' "$BASE/hooks/hooks.json" >/dev/null 2>&1 \
  && ok "hooks.json: o hook é async, sem timeout e sem matcher" || bad "hooks.json: entrada async em falta"
jq -e '[.hooks.SessionStart[] | select(.hooks[].command | test("session-start-pendentes")) | has("matcher")] | any | not' "$BASE/hooks/hooks.json" >/dev/null 2>&1 \
  && ok "hooks.json: sem matcher (corre também em compact e fork)" || bad "hooks.json: tem matcher"

# Duas sessões fechadas: itens no ledger e o JSON com as duas contagens
projecto a alfa:rollover beta:backups
hook "$CW" atual
[ "$RC" = 0 ] && [ "$(itens "$CW")" = 2 ] && ok "duas sessões fechadas: 2 itens no ledger, exit 0" || bad "captura: rc=$RC itens=$(itens "$CW")"
[ "$(ctx)" = "$(linha 2 2)" ] && ok "o JSON diz N=2 novos e M=2 por triar" || bad "contexto: '$(ctx)'"
[ "$(jq -c 'keys' "$T/out")" = '["hookSpecificOutput"]' ] && ok "a saída é só o objecto hookSpecificOutput" || bad "forma da saída: $(cat "$T/out")"
[ ! -s "$T/err" ] && ok "caminho feliz: stderr vazio" || bad "stderr no caminho feliz: $(cat "$T/err")"

# Segunda invocação sem transcrições novas: 0 novos, 2 por triar (o Claude Code deduplica a entrega)
L="$(LG path --cwd "$CW")"; cp "$L" "$T/ledger-1"
hook "$CW" atual
[ "$RC" = 0 ] && [ "$(ctx)" = "$(linha 0 2)" ] && cmp -s "$L" "$T/ledger-1" && ok "segunda invocação: 0 novos, 2 por triar, ledger igual" || bad "segunda invocação: rc=$RC ctx='$(ctx)'"
[ "$(estado_linhas "$CW")" = 2 ] && ok "o estado da varredura foi gravado (uma linha por sessão)" || bad "estado: $(estado_linhas "$CW") linhas"

# Transcrição nova entre invocações: só ela conta como nova
sessao gama "plano do dns"
hook "$CW" atual
[ "$RC" = 0 ] && [ "$(ctx)" = "$(linha 1 3)" ] && [ "$(itens "$CW")" = 3 ] && ok "transcrição nova: 1 novo, 3 por triar" || bad "transcrição nova: '$(ctx)'"

# Projecto limpo (transcrições sem pendência nenhuma): sem saída, estado gravado, segunda corrida sem varrer
projecto n
printf '{"type":"user","timestamp":"2026-12-01T10:00:00Z","message":{"content":"bom dia"}}\n{"type":"assistant","timestamp":"2026-12-01T10:00:00Z","message":{"content":[{"type":"text","text":"olá"}]}}\n' > "$PD/limpa.jsonl"; touch -t 202001010000 "$PD/limpa.jsonl"
hook "$CW" atual
[ "$RC" = 0 ] && [ ! -s "$T/out" ] && [ "$(itens "$CW")" = 0 ] && ok "projecto limpo: N=0 e M=0, não emite nada" || bad "projecto limpo: rc=$RC out='$(cat "$T/out")'"
[ "$(estado_linhas "$CW")" = 1 ] && ok "projecto limpo: a primeira corrida grava o estado da varredura" || bad "projecto limpo: estado com $(estado_linhas "$CW") linhas"
L="$(LG path --cwd "$CW")"; cp "$L" "$T/ledger-1"
hook "$CW" atual
[ "$RC" = 0 ] && [ ! -s "$T/out" ] && cmp -s "$L" "$T/ledger-1" && ok "projecto limpo: a segunda corrida não altera nada" || bad "projecto limpo, segunda corrida: rc=$RC"
"$BASH" "$BASE/lib/pendentes-scan.sh" --cwd "$CW" --exclude-session atual --state <(LG state --cwd "$CW") --state-out "$T/so" >/dev/null 2>&1
[ ! -s "$T/so" ] && ok "projecto limpo: com o estado gravado o scan já não reprocessa a sessão" || bad "projecto limpo: o scan reprocessou"

# Sessão corrente: o id do payload é excluído
projecto b alfa:rollover beta:backups
hook "$CW" alfa
grep -q '^- origem: alfa ' "$(LG path --cwd "$CW")" && bad "a sessão corrente (alfa) contribuiu com itens" || ok "a sessão do payload não contribui com itens"
grep -q '^- origem: beta ' "$(LG path --cwd "$CW")" && ok "as outras sessões contribuem na mesma" || bad "beta devia contribuir"
# Sem id no payload: nada se exclui por id; a exclusão por mtime recente (< 120 s) do scan protege a sessão que arrancou
projecto c alfa:rollover beta:backups; touch "$PD/beta.jsonl"
hook "$CW" ""
grep -q '^- origem: beta ' "$(LG path --cwd "$CW")" && bad "sem id: a sessão recente contribuiu" || ok "sem id no payload: a sessão com mtime recente é excluída pelo scan"
grep -q '^- origem: alfa ' "$(LG path --cwd "$CW")" && ok "sem id no payload: as sessões velhas contribuem" || bad "sem id: alfa devia contribuir"

# Desligado por variável de ambiente
projecto d alfa:rollover beta:backups
printf '{"session_id":"x","cwd":"%s"}' "$CW" | PRUMO_PENDENTES_HOOK=0 "$BASH" "$HOOK" >"$T/out" 2>"$T/err"; RC=$?
[ "$RC" = 0 ] && [ ! -s "$T/out" ] && [ "$(itens "$CW")" = 0 ] && ok "PRUMO_PENDENTES_HOOK=0: não faz nada, exit 0" || bad "desligado: rc=$RC itens=$(itens "$CW")"

# Sem jq no PATH: exit 0, nada escrito, e diz porquê em stderr
projecto e alfa:rollover beta:backups
semfer "$T/sem-jq" jq
printf '{"session_id":"x","cwd":"%s"}' "$CW" | PATH="$T/sem-jq" "$BASH" "$HOOK" >"$T/out" 2>"$T/err"; RC=$?
[ "$RC" = 0 ] && [ ! -s "$T/out" ] && [ "$(itens "$CW")" = 0 ] && ok "sem jq: exit 0 e nada escrito" || bad "sem jq: rc=$RC itens=$(itens "$CW")"
[ -s "$T/err" ] && ok "sem jq: uma nota em stderr (não falha em silêncio)" || bad "sem jq: stderr vazio"

# Orçamento 0: não corre
projecto f alfa:rollover beta:backups
printf '{"session_id":"x","cwd":"%s"}' "$CW" | PRUMO_PENDENTES_HOOK_ORCAMENTO=0 "$BASH" "$HOOK" >"$T/out" 2>"$T/err"; RC=$?
[ "$RC" = 0 ] && [ ! -s "$T/out" ] && [ "$(itens "$CW")" = 0 ] && ok "orçamento 0: exit 0, sem saída e sem escrever" || bad "orçamento 0: rc=$RC"

# Orçamento esgotado a meio: um scan que nunca termina é cortado (a rede única, porque o async não tem timeout)
FP="$T/plugin-falso"; mkdir -p "$FP/lib"; cp "$BASE/lib/"*.sh "$FP/lib/"; ln -s "$BASE/skills" "$FP/skills"   # o scan lê skills/prumo-pendentes/references/deteccao.md
printf '#!/usr/bin/env bash\nsleep 60\n' > "$FP/lib/pendentes-scan.sh"
slow() {  # slow <PATH> — corre o hook com o scan lento e orçamento 1; devolve os segundos gastos em $GASTOS
  local ini; ini=$(date +%s)
  printf '{"session_id":"x","cwd":"%s"}' "$CW" | PATH="$1" CLAUDE_PLUGIN_ROOT="$FP" PRUMO_PENDENTES_HOOK_ORCAMENTO=1 "$BASH" "$HOOK" >"$T/out" 2>"$T/err"; RC=$?
  GASTOS=$(( $(date +%s) - ini ))
}
projecto g alfa:rollover beta:backups
slow "$PATH"
[ "$RC" = 0 ] && [ "$GASTOS" -lt 30 ] && [ ! -s "$T/out" ] && [ "$(itens "$CW")" = 0 ] && ok "scan que não termina: cortado pelo orçamento ($GASTOS s de 60), exit 0, em silêncio" || bad "scan lento: rc=$RC em $GASTOS s"

# O scan falha (exit 3): o hook absorve e sai 0
printf '#!/usr/bin/env bash\nexit 3\n' > "$FP/lib/pendentes-scan.sh"
projecto h alfa:rollover beta:backups
printf '{"session_id":"x","cwd":"%s"}' "$CW" | CLAUDE_PLUGIN_ROOT="$FP" "$BASH" "$HOOK" >"$T/out" 2>"$T/err"; RC=$?
[ "$RC" = 0 ] && [ ! -s "$T/out" ] && [ "$(itens "$CW")" = 0 ] && ok "scan com exit 3: o hook sai 0 em silêncio" || bad "scan exit 3: rc=$RC"

# Append com exit 1 e número (sucesso parcial, R66): os itens entraram, grava o estado e emite
cp "$BASE/lib/pendentes-scan.sh" "$FP/lib/pendentes-scan.sh"
projecto i1 alfa:rollover beta:backups
printf '#!/usr/bin/env bash\ncase "$1" in append) "%s" "%s" "$@"; exit 1;; *) exec "%s" "%s" "$@";; esac\n' "$BASH" "$BASE/lib/pendentes-ledger.sh" "$BASH" "$BASE/lib/pendentes-ledger.sh" > "$FP/lib/pendentes-ledger.sh"
printf '{"session_id":"x","cwd":"%s"}' "$CW" | CLAUDE_PLUGIN_ROOT="$FP" "$BASH" "$HOOK" >"$T/out" 2>"$T/err"; RC=$?
[ "$RC" = 0 ] && [ "$(itens "$CW")" = 2 ] && [ "$(ctx)" = "$(linha 2 2)" ] && ok "append exit 1 com número: os itens entraram e o hook emite" || bad "append exit 1: rc=$RC ctx='$(ctx)'"
[ "$(estado_linhas "$CW")" = 2 ] && ok "append exit 1 com número: o estado é gravado (a recusa não se repete em cada sessão)" || bad "append exit 1: estado com $(estado_linhas "$CW") linhas"
grep -q 'recusou' "$T/err" && ok "append exit 1 com número: stderr diz que houve linhas recusadas" || bad "append exit 1: stderr='$(cat "$T/err")'"
# Append com exit 4 e stdout vazio (o trinco): nada entrou, nada se emite, o estado NÃO se grava
projecto i4 alfa:rollover beta:backups
printf '#!/usr/bin/env bash\ncase "$1" in append) cat >/dev/null; exit 4;; *) exec "%s" "%s" "$@";; esac\n' "$BASH" "$BASE/lib/pendentes-ledger.sh" > "$FP/lib/pendentes-ledger.sh"
printf '{"session_id":"x","cwd":"%s"}' "$CW" | CLAUDE_PLUGIN_ROOT="$FP" "$BASH" "$HOOK" >"$T/out" 2>"$T/err"; RC=$?
[ "$RC" = 0 ] && [ ! -s "$T/out" ] && ok "append exit 4 sem saída: o hook sai 0 sem emitir" || bad "append exit 4: rc=$RC out='$(cat "$T/out")'"
[ "$(estado_linhas "$CW")" = 0 ] && [ "$(itens "$CW")" = 0 ] && ok "append exit 4 sem saída: o estado não é gravado (os itens releem-se)" || bad "append exit 4: estado com $(estado_linhas "$CW") linhas"

# Orçamento esgotado antes da escrita (I2): o `append` não arranca e o ledger fica byte a byte igual. O `state` lento gasta o
# orçamento de 1 s; o scan corre e termina no piso de 1 s; sem orçamento por gastar o hook sai sem escrever e a sessão
# seguinte, com orçamento, não perdeu nada.
projecto o1 alfa:rollover
hook "$CW" atual
L="$(LG path --cwd "$CW")"; sessao beta "backups"; cp "$L" "$T/ledger-o1"
printf '#!/usr/bin/env bash\ncase "$1" in\n  append) touch "%s"; exec "%s" "%s" "$@";;\n  state) case " $* " in *" --write "*) exec "%s" "%s" "$@";; *) exec sleep 2;; esac;;\n  *) exec "%s" "%s" "$@";;\nesac\n' "$T/append-correu" "$BASH" "$BASE/lib/pendentes-ledger.sh" "$BASH" "$BASE/lib/pendentes-ledger.sh" "$BASH" "$BASE/lib/pendentes-ledger.sh" > "$FP/lib/pendentes-ledger.sh"
rm -f "$T/append-correu"
printf '{"session_id":"atual","cwd":"%s"}' "$CW" | CLAUDE_PLUGIN_ROOT="$FP" PRUMO_PENDENTES_HOOK_ORCAMENTO=1 "$BASH" "$HOOK" >"$T/out" 2>"$T/err"; RC=$?
[ "$RC" = 0 ] && [ ! -e "$T/append-correu" ] && [ ! -s "$T/out" ] && ok "orçamento esgotado pelo scan: o append não arranca, exit 0, sem saída" || bad "orçamento esgotado: rc=$RC append=$([ -e "$T/append-correu" ] && echo correu || echo não)"
cmp -s "$L" "$T/ledger-o1" && ok "orçamento esgotado: o ledger fica byte a byte igual (nem estado, nem item)" || bad "orçamento esgotado: o ledger mudou"
grep -q 'orçamento esgotado' "$T/err" && ok "orçamento esgotado: diz em stderr que a escrita fica para a próxima sessão" || bad "orçamento esgotado: stderr='$(cat "$T/err")'"
hook "$CW" atual
[ "$RC" = 0 ] && [ "$(itens "$CW")" = 2 ] && [ "$(ctx)" = "$(linha 1 2)" ] && ok "sessão seguinte, com orçamento: o que ficou por escrever entra (nada se perdeu)" || bad "sessão seguinte: rc=$RC itens=$(itens "$CW") ctx='$(ctx)'"
[ "$(wc -l < "$T/out" | tr -d ' ')" = 1 ] && ok "o JSON emitido é uma só linha (jq -c, sem exigir o Claude Code 2.1.295)" || bad "JSON em várias linhas: $(wc -l < "$T/out") linhas"

# Sem timeout/gtimeout: o fallback perl captura e corta
semfer "$T/sem-timeout" timeout gtimeout
projecto k alfa:rollover beta:backups
printf '{"session_id":"atual","cwd":"%s"}' "$CW" | PATH="$T/sem-timeout" "$BASH" "$HOOK" >"$T/out" 2>"$T/err"; RC=$?
[ "$RC" = 0 ] && [ "$(itens "$CW")" = 2 ] && [ "$(ctx)" = "$(linha 2 2)" ] && [ ! -s "$T/err" ] && ok "sem timeout: o fallback perl captura, stderr vazio" || bad "fallback perl: rc=$RC ctx='$(ctx)' err='$(cat "$T/err")'"
printf '#!/usr/bin/env bash\nsleep 60\n' > "$FP/lib/pendentes-scan.sh"; cp "$BASE/lib/pendentes-ledger.sh" "$FP/lib/"
projecto l alfa:rollover
slow "$T/sem-timeout"
[ "$RC" = 0 ] && [ "$GASTOS" -lt 30 ] && [ ! -s "$T/out" ] && ok "sem timeout: o fallback perl corta um scan que não termina ($GASTOS s de 60)" || bad "perl e scan lento: rc=$RC em $GASTOS s"
# Sem timeout nem perl: corre na mesma, sem prazo, e di-lo em stderr
semfer "$T/sem-nada" timeout gtimeout perl
projecto m alfa:rollover beta:backups
printf '{"session_id":"atual","cwd":"%s"}' "$CW" | PATH="$T/sem-nada" "$BASH" "$HOOK" >"$T/out" 2>"$T/err"; RC=$?
[ "$RC" = 0 ] && [ "$(itens "$CW")" = 2 ] && [ "$(ctx)" = "$(linha 2 2)" ] && ok "sem timeout nem perl: varre na mesma, sem prazo" || bad "sem nada: rc=$RC itens=$(itens "$CW") ctx='$(ctx)'"
[ -s "$T/err" ] && ok "sem timeout nem perl: diz em stderr que corre sem prazo" || bad "sem timeout nem perl: stderr vazio"

# Payload ilegível: cai para o ambiente e não rebenta
projecto j alfa:rollover beta:backups
printf 'isto não é json' | CLAUDE_PROJECT_DIR="$CW" "$BASH" "$HOOK" >"$T/out" 2>"$T/err"; RC=$?
[ "$RC" = 0 ] && [ "$(itens "$CW")" = 2 ] && ok "payload ilegível: usa CLAUDE_PROJECT_DIR e captura na mesma" || bad "payload ilegível: rc=$RC"

# O ledger real do utilizador não foi tocado: tudo ficou em $T/home
[ -d "$T/home/.prumo/pendentes" ] && ok "o ledger ficou no HOME isolado" || bad "sem ledger no HOME isolado"

echo "$PASS ok, $FAIL falhas"
[ "$FAIL" = 0 ]
