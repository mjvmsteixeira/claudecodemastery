#!/usr/bin/env bash
# Teste do wrapper design-md-lint.sh. Uso: design-md-lint.test.sh <caminho-do-wrapper>
set -u

WRAPPER="${1:?uso: $0 <caminho-do-wrapper>}"
WRAPPER="$(cd "$(dirname "$WRAPPER")" && pwd)/$(basename "$WRAPPER")"
FIX="$(cd "$(dirname "$0")" && pwd)/fixtures/design-md"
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

# Corre o wrapper; guarda stdout em $OUT e exit em $RC.
run() { OUT="$(bash "$WRAPPER" "$@" 2>/dev/null)"; RC=$?; }

caso1() {
  run "$FIX/ok.md"
  [ "$RC" -eq 0 ] \
    && printf '%s' "$OUT" | jq -e '.summary.errors == 0' >/dev/null \
    && printf '%s' "$OUT" | jq -e '[.findings[] | select(.rule == "contrast-ratio")] | length == 0' >/dev/null
}
caso2() {
  run "$FIX/low-contrast.md"
  [ "$RC" -eq 0 ] \
    && printf '%s' "$OUT" | jq -e '[.findings[] | select(.rule == "contrast-ratio")] | length > 0' >/dev/null \
    && printf '%s' "$OUT" | jq -e '[.findings[] | select(.rule == "section-order")] | length > 0' >/dev/null
}
caso3() {
  run "$FIX/broken-ref.md"
  [ "$RC" -eq 1 ] \
    && printf '%s' "$OUT" | jq -e '[.findings[] | select(.rule == "broken-ref")] | length > 0' >/dev/null
}
caso4() {
  run /nao/existe/DESIGN.md
  [ "$RC" -eq 2 ] \
    && printf '%s' "$OUT" | jq -er '.error' | grep -qF '/nao/existe/DESIGN.md'
}
caso5() {
  local bin="$TMP/bin" ferramenta alvo
  mkdir -p "$bin"
  for ferramenta in jq bash; do
    alvo="$(command -v "$ferramenta")" || return 1
    ln -s "$alvo" "$bin/$ferramenta"
  done
  # Garante que o npx não resolve neste PATH, independentemente da máquina.
  if env PATH="$bin:/usr/bin:/bin" bash -c 'command -v npx' >/dev/null 2>&1; then
    echo "     (npx resolve em $bin:/usr/bin:/bin; caso inválido)"
    return 1
  fi
  OUT="$(env PATH="$bin:/usr/bin:/bin" "$bin/bash" "$WRAPPER" "$FIX/ok.md" 2>/dev/null)"; RC=$?
  [ "$RC" -eq 3 ] \
    && printf '%s' "$OUT" | jq -e '.unavailable | length > 0' >/dev/null
}
caso6() {
  mkdir -p "$TMP/dir com espaço"
  cp "$FIX/ok.md" "$TMP/dir com espaço/DESIGN.md"
  run "$TMP/dir com espaço/DESIGN.md"
  [ "$RC" -eq 0 ]
}

caso7() {
  local bin="$TMP/bin7"
  mkdir -p "$bin"
  ln -s "$(command -v jq)" "$bin/jq"
  printf '#!/bin/sh\necho "lixo que nao e json"\necho "primeira linha de erro" >&2\necho "npm ERR! network ENOTFOUND" >&2\nexit 1\n' > "$bin/npx"
  chmod +x "$bin/npx"
  OUT="$(env PATH="$bin:$PATH" bash "$WRAPPER" "$FIX/ok.md" 2>/dev/null)"; RC=$?
  [ "$RC" -eq 3 ] \
    && printf '%s' "$OUT" | jq -er '.unavailable' | grep -qF 'npm ERR! network ENOTFOUND'
}

check "ok.md: sem erros nem contraste" caso1
check "low-contrast.md: contrast-ratio e section-order" caso2
check "broken-ref.md: exit 1 e broken-ref" caso3
check "ficheiro inexistente: exit 2 com o caminho" caso4
check "sem npx: exit 3 com unavailable" caso5
check "caminho com espaços: exit 0" caso6
check "npx falha com saída não-JSON: exit 3 com razão do stderr" caso7

echo "PASS $pass/$total"
[ "$pass" -eq "$total" ]
