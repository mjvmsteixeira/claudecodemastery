#!/usr/bin/env bash
# pendentes-delta.sh — o que mudou no ledger entre dois instantâneos de `pendentes-ledger.sh read`.
#
# Uso:  pendentes-delta.sh <antes.tsv> <depois.tsv>
# Cada ficheiro é a saída de `read` (id · estado · classe · confiança · título). Um ficheiro vazio ou em falta
# é um ledger sem itens. Saída: uma linha `chave=valor`, todos os números calculados a partir dos dois ficheiros.
#   antes agora           itens em cada instantâneo
#   novos sairam          ids só em `depois` / só em `antes`
#   novos_abertos         dos novos, os que estão aberto em `depois` (um novo que a triagem fechou no mesmo run não conta)
#   triados               estavam por-triar em `antes` e já não estão em `depois`
#   regrediram            o inverso de triados: estavam noutro estado e voltaram a por-triar (edição à mão)
#   resolveram            passaram a resolvido (novos incluídos)
#   caducaram             passaram a caducado (novos incluídos)
#   descartaram           passaram a descartado (novos incluídos)
#   reabriram             estavam em resolvido, descartado, caducado ou promovido e estão aberto
#   promoveram            passaram a promovido (novos incluídos)
#   por_triar abertos resolvidos caducados descartados promovidos   totais de `depois`
#   mudou                 1 se algum de novos, sairam, triados, regrediram, resolveram, caducaram, descartaram, reabriram ou promoveram é > 0
# Exit 2: argumentos em falta.
[ "$#" = 2 ] || { echo "uso: pendentes-delta.sh <antes.tsv> <depois.tsv>" >&2; exit 2; }
A="$1"; D="$2"
[ -r "$A" ] || A=/dev/null
[ -r "$D" ] || D=/dev/null
awk -F'\t' -v antes_f="$A" '
  BEGIN { while ((getline l < antes_f) > 0) { split(l, c, "\t"); antes[c[1]] = c[2]; na++ } close(antes_f) }
  { agora[$1] = $2; nd++; t[$2]++
    if (!($1 in antes)) { novos++; if ($2 == "aberto") novos_abertos++ }
    if (!($1 in antes) || $2 != antes[$1]) {
      if ($2 == "resolvido") resolveram++
      else if ($2 == "caducado") caducaram++
      else if ($2 == "descartado") descartaram++
      else if ($2 == "promovido") promoveram++
      else if ($2 == "aberto" && ($1 in antes) && (antes[$1] == "resolvido" || antes[$1] == "descartado" || antes[$1] == "caducado" || antes[$1] == "promovido")) reabriram++
      if (($1 in antes) && antes[$1] == "por-triar") triados++
      if (($1 in antes) && $2 == "por-triar") regrediram++
    } }
  END {
    for (i in antes) if (!(i in agora)) sairam++
    m = novos + sairam + triados + regrediram + resolveram + caducaram + descartaram + reabriram + promoveram
    printf "antes=%d agora=%d novos=%d novos_abertos=%d sairam=%d triados=%d regrediram=%d resolveram=%d caducaram=%d descartaram=%d reabriram=%d promoveram=%d por_triar=%d abertos=%d resolvidos=%d caducados=%d descartados=%d promovidos=%d mudou=%d\n",
      na, nd, novos, novos_abertos, sairam, triados, regrediram, resolveram, caducaram, descartaram, reabriram, promoveram, t["por-triar"], t["aberto"], t["resolvido"], t["caducado"], t["descartado"], t["promovido"], (m > 0)
  }' "$D"
