#!/usr/bin/env bash
# Teste do wrapper mwg-legacy-scan.sh. Uso: mwg-legacy-scan.test.sh <caminho-do-wrapper>
set -u

WRAPPER="${1:?uso: $0 <caminho-do-wrapper>}"
WRAPPER="$(cd "$(dirname "$WRAPPER")" && pwd)/$(basename "$WRAPPER")"
FIX="$(cd "$(dirname "$0")" && pwd)/fixtures/modern-web"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

pass=0
total=0
check() {
  local nome="$1"; shift
  total=$((total + 1))
  if "$@"; then
    pass=$((pass + 1))
    echo "ok   - $nome"
  else
    echo "FAIL - $nome"
  fi
}

run() { OUT="$(bash "$WRAPPER" "$@" 2>/dev/null)"; RC=$?; }

caso1() {
  run "$FIX/legado"
  [ "$RC" -eq 0 ] \
    && printf '%s' "$OUT" | jq -e '.totalFindings >= 1' >/dev/null \
    && printf '%s' "$OUT" | jq -e '[.guides[].rules[].ruleId] | index("js/promise-with-resolvers") != null' >/dev/null \
    && printf '%s' "$OUT" | jq -e '[.guides[].rules[] | select(.verifierRubric.keepWhen and .verifierRubric.dropWhen)] | length >= 1' >/dev/null
}
caso2() {
  run /nao/existe/projecto
  [ "$RC" -eq 2 ] \
    && printf '%s' "$OUT" | jq -er '.error' | grep -qF '/nao/existe/projecto'
}
caso3() {
  local bin="$TMP/bin" ferramenta alvo
  mkdir -p "$bin"
  for ferramenta in jq bash; do
    alvo="$(command -v "$ferramenta")" || return 1
    ln -s "$alvo" "$bin/$ferramenta"
  done
  if env PATH="$bin:/usr/bin:/bin" bash -c 'command -v npx' >/dev/null 2>&1; then
    echo "     (npx resolve em $bin:/usr/bin:/bin; caso inválido)"
    return 1
  fi
  OUT="$(env PATH="$bin:/usr/bin:/bin" "$bin/bash" "$WRAPPER" "$FIX/legado" 2>/dev/null)"; RC=$?
  [ "$RC" -eq 3 ] \
    && printf '%s' "$OUT" | jq -e '.unavailable | length > 0' >/dev/null
}
caso4() {
  local bin="$TMP/bin4"
  mkdir -p "$bin"
  ln -s "$(command -v jq)" "$bin/jq"
  printf '#!/bin/sh\necho "lixo que nao e json"\necho "primeira linha de erro" >&2\necho "npm ERR! network ENOTFOUND" >&2\nexit 1\n' > "$bin/npx"
  chmod +x "$bin/npx"
  OUT="$(env PATH="$bin:$PATH" bash "$WRAPPER" "$FIX/legado" 2>/dev/null)"; RC=$?
  [ "$RC" -eq 3 ] \
    && printf '%s' "$OUT" | jq -er '.unavailable' | grep -qF 'npm ERR! network ENOTFOUND'
}
caso5() {
  # JSON válido mas sem a forma do legacy-scan (ex.: {"error"}) não conta como "correu".
  local bin="$TMP/bin5"
  mkdir -p "$bin"
  ln -s "$(command -v jq)" "$bin/jq"
  printf '#!/bin/sh\necho "{\\"error\\": \\"qualquer\\"}"\nexit 1\n' > "$bin/npx"
  chmod +x "$bin/npx"
  OUT="$(env PATH="$bin:$PATH" bash "$WRAPPER" "$FIX/legado" 2>/dev/null)"; RC=$?
  [ "$RC" -eq 3 ] && printf '%s' "$OUT" | jq -e '.unavailable' >/dev/null
}
caso6() {
  mkdir -p "$TMP/dir com espaço"
  cp "$FIX/legado/index.html" "$TMP/dir com espaço/"
  run "$TMP/dir com espaço"
  [ "$RC" -eq 0 ] && printf '%s' "$OUT" | jq -e '.totalFindings == 0' >/dev/null
}

check "fixture legada: exit 0, findings e rubric keepWhen/dropWhen" caso1
check "caminho inexistente: exit 2 com o caminho" caso2
check "sem npx: exit 3 com unavailable" caso3
check "npx falha com saída não-JSON: exit 3 com razão do stderr" caso4
check "JSON sem a forma do scan: exit 3" caso5
check "caminho com espaços sem padrões: exit 0, 0 findings" caso6

echo "PASS $pass/$total"
[ "$pass" -eq "$total" ]
