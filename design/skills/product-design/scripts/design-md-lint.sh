#!/usr/bin/env bash
# Wrapper do lint de DESIGN.md (CLI publicada @google/design.md, versão fixada).
# Uso: design-md-lint.sh <ficheiro>
# stdout é sempre um único objecto JSON.
#   exit 0  lint correu, sem erros      -> JSON da CLI tal e qual
#   exit 1  lint correu, com erros      -> JSON da CLI tal e qual
#   exit 2  ficheiro inexistente        -> {"error": "..."}
#   exit 3  lint indisponível           -> {"unavailable": "..."}
set -u

DESIGN_MD_CLI="@google/design.md@0.4.0"

if [ $# -ne 1 ]; then
  jq -n '{error: "uso: design-md-lint.sh <ficheiro>"}'
  exit 2
fi

ficheiro="$1"

if [ ! -r "$ficheiro" ] || [ ! -f "$ficheiro" ]; then
  jq -n --arg f "$ficheiro" '{error: ("ficheiro inexistente ou ilegível: " + $f)}'
  exit 2
fi

indisponivel() {
  jq -n --arg r "${1:0:200}" '{unavailable: $r}'
  exit 3
}

command -v npx >/dev/null 2>&1 || indisponivel "npx não encontrado no PATH"

if [ -d "$ficheiro" ]; then
  ficheiro_abs="$(cd "$ficheiro" && pwd)"
else
  ficheiro_abs="$(cd "$(dirname "$ficheiro")" && pwd)/$(basename "$ficheiro")"
fi

# O npx corre num directório vazio e contra o registry público: o .npmrc ou um bin local
# do projecto auditado não podem substituir a CLI fixada.
err_file="$(mktemp)"
vazio="$(mktemp -d)"
trap 'rm -f "$err_file"; rm -rf "$vazio"' EXIT

# Timeout e retries limitados: com o registry inacessível o npm tentaria durante
# minutos; aqui falha depressa e cai em "indisponível" (exit 3).
saida="$(cd "$vazio" && npm_config_registry=https://registry.npmjs.org/ npm_config_fetch_timeout=15000 npm_config_fetch_retries=0 npx -y "$DESIGN_MD_CLI" lint --format json "$ficheiro_abs" 2>"$err_file")"

# "Correu" significa que o stdout da CLI tem .summary; o exit code sozinho não
# distingue erros do lint de falhas do npx (ex.: sem rede).
if printf '%s' "$saida" | jq -e '.summary' >/dev/null 2>&1; then
  printf '%s\n' "$saida"
  [ "$(printf '%s' "$saida" | jq '.summary.errors')" -gt 0 ] && exit 1
  exit 0
fi

razao="$(grep -v '^[[:space:]]*$' "$err_file" | tail -n 1)"
indisponivel "${razao:-saída da CLI não é JSON de lint}"
