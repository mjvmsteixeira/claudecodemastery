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
# hook <cwd> [session_id] — payload no stdin; stdout em $T/out, stderr em $T/err, exit em $RC
hook() {
  printf '{"session_id":"%s","cwd":"%s","hook_event_name":"SessionStart"}' "${2:-}" "$1" | "$BASH" "$HOOK" >"$T/out" 2>"$T/err"; RC=$?
}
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

[ -x "$HOOK" ] && ok "o hook existe e é executável" || { bad "o hook não existe ou não é executável"; echo "$PASS ok, $FAIL falhas"; exit 1; }

# Duas sessões fechadas: itens no ledger e a linha com a contagem certa
projecto a alfa:rollover beta:backups
hook "$CW" atual
N="$(itens "$CW")"
[ "$RC" = 0 ] && [ "$N" = 2 ] && ok "duas sessões fechadas: 2 itens no ledger, exit 0" || bad "captura: rc=$RC itens=$N err=$(cat "$T/err")"
[ "$(cat "$T/out")" = "prumo: $N candidatos novos a pendente por triar — /prumo-pendentes" ] && ok "a linha diz a contagem certa" || bad "linha: '$(cat "$T/out")' (esperava $N)"
[ "$(wc -l < "$T/out" | tr -d ' ')" = 1 ] && ok "no máximo uma linha de saída" || bad "mais de uma linha"

# Segunda invocação sem transcrições novas
hook "$CW" atual
[ "$RC" = 0 ] && [ ! -s "$T/out" ] && [ "$(itens "$CW")" = "$N" ] && ok "segunda invocação: nada novo, nada impresso, ledger igual" || bad "segunda invocação: rc=$RC out='$(cat "$T/out")'"
# O estado foi gravado: a segunda não releu as sessões
grep -q '^<!-- estado-varredura' "$(LG path --cwd "$CW")" && ok "o estado da varredura foi gravado a seguir ao append" || bad "estado não gravado"

# Transcrição nova entre invocações: só ela conta
sessao gama "plano do dns"
hook "$CW" atual
[ "$RC" = 0 ] && [ "$(cat "$T/out")" = "prumo: 1 candidatos novos a pendente por triar — /prumo-pendentes" ] && [ "$(itens "$CW")" = 3 ] && ok "transcrição nova: só ela conta (1 candidato, 3 no ledger)" || bad "transcrição nova: '$(cat "$T/out")'"

# Sessão corrente: o id do payload é excluído
projecto b alfa:rollover beta:backups
hook "$CW" alfa
ORIG="$(LG read --cwd "$CW" | wc -l | tr -d ' ')"
grep -q '^- origem: alfa ' "$(LG path --cwd "$CW")" && bad "a sessão corrente (alfa) contribuiu com itens" || ok "a sessão do payload não contribui com itens"
grep -q '^- origem: beta ' "$(LG path --cwd "$CW")" && ok "as outras sessões contribuem na mesma" || bad "beta devia contribuir"
# Sem id no payload: a transcrição mais recente da pasta é a corrente
projecto c alfa:rollover beta:backups; touch -t 202001020000 "$PD/beta.jsonl"
hook "$CW" ""
grep -q '^- origem: beta ' "$(LG path --cwd "$CW")" && bad "sem id: a transcrição mais recente contribuiu" || ok "sem id no payload: a transcrição mais recente é excluída"
grep -q '^- origem: alfa ' "$(LG path --cwd "$CW")" && ok "sem id no payload: as restantes contribuem" || bad "sem id: alfa devia contribuir"

# Desligado por variável de ambiente
projecto d alfa:rollover beta:backups
printf '{"session_id":"x","cwd":"%s"}' "$CW" | PRUMO_PENDENTES_HOOK=0 "$BASH" "$HOOK" >"$T/out" 2>"$T/err"; RC=$?
[ "$RC" = 0 ] && [ ! -s "$T/out" ] && [ "$(itens "$CW")" = 0 ] && ok "PRUMO_PENDENTES_HOOK=0: não faz nada, exit 0" || bad "desligado: rc=$RC itens=$(itens "$CW")"

# Sem jq no PATH: exit 0, nada escrito, e diz porquê em stderr
projecto e alfa:rollover beta:backups
# (PATH igual ao do utilizador, menos o jq: o macOS traz um em /usr/bin, por isso não basta encurtar o PATH)
SJ="$T/sem-jq"; mkdir -p "$SJ"; OLDIFS="$IFS"; IFS=:
for d in $PATH; do for f in "$d"/*; do [ -x "$f" ] && [ ! -d "$f" ] && [ "${f##*/}" != jq ] && ln -sf "$f" "$SJ/${f##*/}" 2>/dev/null; done; done
IFS="$OLDIFS"
printf '{"session_id":"x","cwd":"%s"}' "$CW" | PATH="$SJ" "$BASH" "$HOOK" >"$T/out" 2>"$T/err"; RC=$?
[ "$RC" = 0 ] && [ ! -s "$T/out" ] && [ "$(itens "$CW")" = 0 ] && ok "sem jq: exit 0 e nada escrito" || bad "sem jq: rc=$RC itens=$(itens "$CW")"
[ -s "$T/err" ] && ok "sem jq: uma nota em stderr (não falha em silêncio)" || bad "sem jq: stderr vazio"

# Orçamento a 0: sai depressa, em silêncio, sem escrever
projecto f alfa:rollover beta:backups
INI=$(date +%s)
printf '{"session_id":"x","cwd":"%s"}' "$CW" | PRUMO_PENDENTES_HOOK_ORCAMENTO=0 "$BASH" "$HOOK" >"$T/out" 2>"$T/err"; RC=$?
[ "$RC" = 0 ] && [ $(( $(date +%s) - INI )) -lt 1 ] && [ ! -s "$T/out" ] && [ "$(itens "$CW")" = 0 ] && ok "orçamento 0: exit 0 em menos de 1 s, sem saída e sem escrever" || bad "orçamento 0: rc=$RC"

# Orçamento esgotado a meio: um scan lento é cortado, o hook sai 0 em silêncio
FP="$T/plugin-lento"; mkdir -p "$FP/lib"; cp "$BASE/lib/"*.sh "$FP/lib/"
printf '#!/usr/bin/env bash\nsleep 30\n' > "$FP/lib/pendentes-scan.sh"
projecto g alfa:rollover beta:backups
INI=$(date +%s)
printf '{"session_id":"x","cwd":"%s"}' "$CW" | CLAUDE_PLUGIN_ROOT="$FP" PRUMO_PENDENTES_HOOK_ORCAMENTO=1 "$BASH" "$HOOK" >"$T/out" 2>"$T/err"; RC=$?
[ "$RC" = 0 ] && [ $(( $(date +%s) - INI )) -lt 5 ] && [ ! -s "$T/out" ] && ok "scan lento: cortado ao fim do orçamento, exit 0, em silêncio" || bad "scan lento: rc=$RC em $(( $(date +%s) - INI )) s"

# O scan falha (exit 3): o hook absorve, sai 0 e não grava estado
printf '#!/usr/bin/env bash\nexit 3\n' > "$FP/lib/pendentes-scan.sh"
projecto h alfa:rollover beta:backups
printf '{"session_id":"x","cwd":"%s"}' "$CW" | CLAUDE_PLUGIN_ROOT="$FP" "$BASH" "$HOOK" >"$T/out" 2>"$T/err"; RC=$?
[ "$RC" = 0 ] && [ ! -s "$T/out" ] && [ "$(itens "$CW")" = 0 ] && ok "scan com exit 3: o hook sai 0 em silêncio" || bad "scan exit 3: rc=$RC"

# Append que falha (qualquer exit != 0, p. ex. o futuro 4): sai 0, sem linha e SEM gravar o estado
cp "$BASE/lib/pendentes-scan.sh" "$FP/lib/pendentes-scan.sh"
for rc in 1 4; do
  projecto "i$rc" alfa:rollover beta:backups
  printf '#!/usr/bin/env bash\ncase "$1" in append) cat >/dev/null; echo 7; exit %s;; *) exec "%s" "$@";; esac\n' "$rc" "$BASE/lib/pendentes-ledger.sh" > "$FP/lib/pendentes-ledger.sh"
  printf '{"session_id":"x","cwd":"%s"}' "$CW" | CLAUDE_PLUGIN_ROOT="$FP" "$BASH" "$HOOK" >"$T/out" 2>"$T/err"; RC=$?
  [ "$RC" = 0 ] && [ ! -s "$T/out" ] && ok "append com exit $rc: o hook sai 0 sem imprimir linha" || bad "append exit $rc: rc=$RC out='$(cat "$T/out")'"
  [ ! -f "$(LG path --cwd "$CW")" ] || ! grep -q '^<!-- estado-varredura' "$(LG path --cwd "$CW")" && ok "append com exit $rc: o estado não é gravado (os itens não se perdem)" || bad "estado gravado após append falhado (exit $rc)"
done

# Sem timeout/gtimeout: o fallback perl impõe o orçamento (captura e corte); sem perl também, não varre e diz porquê
semfer() {  # semfer <dir> <nome…> — PATH do utilizador sem os executáveis nomeados
  local dir="$1"; shift; mkdir -p "$dir"; local d f n x
  OLDIFS="$IFS"; IFS=:
  for d in $PATH; do for f in "$d"/*; do
    [ -x "$f" ] && [ ! -d "$f" ] || continue
    n="${f##*/}"; for x in "$@"; do [ "$n" = "$x" ] && continue 2; done
    ln -sf "$f" "$dir/$n" 2>/dev/null
  done; done
  IFS="$OLDIFS"
}
semfer "$T/sem-timeout" timeout gtimeout
projecto k alfa:rollover beta:backups
printf '{"session_id":"atual","cwd":"%s"}' "$CW" | PATH="$T/sem-timeout" "$BASH" "$HOOK" >"$T/out" 2>"$T/err"; RC=$?
[ "$RC" = 0 ] && [ "$(itens "$CW")" = 2 ] && [ "$(cat "$T/out")" = "prumo: 2 candidatos novos a pendente por triar — /prumo-pendentes" ] && ok "sem timeout: o fallback perl captura" || bad "fallback perl: rc=$RC out='$(cat "$T/out")'"
projecto l alfa:rollover
printf '#!/usr/bin/env bash\nsleep 30\n' > "$FP/lib/pendentes-scan.sh"
INI=$(date +%s)
printf '{"session_id":"x","cwd":"%s"}' "$CW" | PATH="$T/sem-timeout" CLAUDE_PLUGIN_ROOT="$FP" PRUMO_PENDENTES_HOOK_ORCAMENTO=1 "$BASH" "$HOOK" >"$T/out" 2>"$T/err"; RC=$?
[ "$RC" = 0 ] && [ $(( $(date +%s) - INI )) -lt 5 ] && [ ! -s "$T/out" ] && ok "sem timeout: o fallback perl corta um scan lento" || bad "perl e scan lento: rc=$RC em $(( $(date +%s) - INI )) s"
semfer "$T/sem-nada" timeout gtimeout perl
projecto m alfa:rollover beta:backups
printf '{"session_id":"atual","cwd":"%s"}' "$CW" | PATH="$T/sem-nada" "$BASH" "$HOOK" >"$T/out" 2>"$T/err"; RC=$?
[ "$RC" = 0 ] && [ ! -s "$T/out" ] && [ "$(itens "$CW")" = 0 ] && ok "sem timeout nem perl: exit 0 e não varre" || bad "sem nada: rc=$RC itens=$(itens "$CW")"
[ -s "$T/err" ] && ok "sem timeout nem perl: diz porquê em stderr" || bad "sem timeout nem perl: stderr vazio"

# Projecto limpo (transcrições sem pendência nenhuma): a primeira corrida grava o estado, a segunda não volta a varrer
projecto n
printf '{"type":"user","timestamp":"2026-12-01T10:00:00Z","message":{"content":"bom dia"}}\n{"type":"assistant","timestamp":"2026-12-01T10:00:00Z","message":{"content":[{"type":"text","text":"olá"}]}}\n' > "$PD/limpa.jsonl"; touch -t 202001010000 "$PD/limpa.jsonl"
hook "$CW" atual
L="$(LG path --cwd "$CW")"
[ "$RC" = 0 ] && [ ! -s "$T/out" ] && [ "$(itens "$CW")" = 0 ] && ok "projecto limpo: sem itens e sem linha" || bad "projecto limpo: rc=$RC out='$(cat "$T/out")'"
[ -n "$(LG state --cwd "$CW")" ] && grep -q '^limpa	' <(LG state --cwd "$CW") && ok "projecto limpo: a primeira corrida grava o estado da varredura (limpa tem linha)" || bad "projecto limpo: estado vazio depois da primeira corrida"
cp "$L" "$T/ledger-1"
hook "$CW" atual
[ "$RC" = 0 ] && [ ! -s "$T/out" ] && cmp -s "$L" "$T/ledger-1" && ok "projecto limpo: a segunda corrida não altera nada" || bad "projecto limpo, segunda corrida: rc=$RC"
# prova de que não volta a varrer: com o estado gravado, o scan não reprocessa a sessão (state-out vazio)
"$BASH" "$BASE/lib/pendentes-scan.sh" --cwd "$CW" --exclude-session atual --state <(LG state --cwd "$CW") --state-out "$T/so" >/dev/null 2>&1
[ ! -s "$T/so" ] && ok "projecto limpo: com o estado gravado o scan já não reprocessa a sessão" || bad "projecto limpo: o scan reprocessou (state-out não vazio)"

# Payload ilegível: cai para o ambiente e não rebenta
projecto j alfa:rollover beta:backups; touch -t 202001020000 "$PD/beta.jsonl"
printf 'isto não é json' | CLAUDE_PROJECT_DIR="$CW" "$BASH" "$HOOK" >"$T/out" 2>"$T/err"; RC=$?
[ "$RC" = 0 ] && [ "$(itens "$CW")" -gt 0 ] && ok "payload ilegível: usa CLAUDE_PROJECT_DIR e captura na mesma" || bad "payload ilegível: rc=$RC"

# O ledger real do utilizador não foi tocado: tudo ficou em $T/home
[ -d "$T/home/.prumo/pendentes" ] && ok "o ledger ficou no HOME isolado" || bad "sem ledger no HOME isolado"

echo "$PASS ok, $FAIL falhas"
[ "$FAIL" = 0 ]
