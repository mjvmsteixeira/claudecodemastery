#!/usr/bin/env bash
# Wrapper do legacy-scan do Modern Web Guidance (CLI npm modern-web-guidance, versão fixada).
# Só o legacy-scan, read-only: nunca o fluxo "modernize" que edita ficheiros.
# Uso: mwg-legacy-scan.sh <directório|ficheiro>
# stdout é sempre um único objecto JSON.
#   exit 0  scan correu (com ou sem findings) -> JSON da CLI tal e qual
#   exit 2  caminho inexistente               -> {"error": "..."}
#   exit 3  scan indisponível                 -> {"unavailable": "..."}
set -u

MWG_CLI="modern-web-guidance@1.0.3"

if [ $# -ne 1 ]; then
  jq -n '{error: "uso: mwg-legacy-scan.sh <caminho>"}'
  exit 2
fi

alvo="$1"

if [ ! -e "$alvo" ]; then
  jq -n --arg f "$alvo" '{error: ("caminho inexistente: " + $f)}'
  exit 2
fi

indisponivel() {
  jq -n --arg r "${1:0:200}" '{unavailable: $r}'
  exit 3
}

command -v npx >/dev/null 2>&1 || indisponivel "npx não encontrado no PATH"

if [ -d "$alvo" ]; then
  alvo_abs="$(cd "$alvo" && pwd)"
else
  alvo_abs="$(cd "$(dirname "$alvo")" && pwd)/$(basename "$alvo")"
fi

# O npx corre num directório vazio e contra o registry público: o .npmrc ou um bin local
# do projecto auditado não podem substituir a CLI fixada.
err_file="$(mktemp)"
vazio="$(mktemp -d)"
trap 'rm -f "$err_file"; rm -rf "$vazio"' EXIT

# Timeout e retries limitados: sem rede falha depressa e cai em "indisponível" (exit 3).
saida="$(cd "$vazio" && npm_config_registry=https://registry.npmjs.org/ npm_config_fetch_timeout=15000 npm_config_fetch_retries=0 npx -y "$MWG_CLI" legacy-scan "$alvo_abs" --json 2>"$err_file")"

# "Correu" significa que o stdout tem a forma do scan (.totalFindings numérico e
# .guides array) e não traz .error; o exit code sozinho não distingue falhas do npx.
if printf '%s' "$saida" | jq -e '(.totalFindings | type == "number") and (.guides | type == "array") and (has("error") | not)' >/dev/null 2>&1; then
  printf '%s\n' "$saida"
  exit 0
fi

razao="$(grep -v '^[[:space:]]*$' "$err_file" | tail -n 1)"
indisponivel "${razao:-saída da CLI não é JSON do legacy-scan}"
