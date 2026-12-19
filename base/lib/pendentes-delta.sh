#!/usr/bin/env bash
# pendentes-delta.sh — o que mudou no ledger entre dois instantâneos de `pendentes-ledger.sh read`.
#
# Uso:  pendentes-delta.sh <antes.tsv> <depois.tsv>
# Cada ficheiro é a saída de `read` (id · estado · classe · confiança · título). Um ficheiro vazio ou em falta
# é um ledger sem itens. Saída: uma linha `chave=valor`, todos os números calculados a partir dos dois ficheiros.
#   antes agora           itens em cada instantâneo
#   novos sairam          ids só em `depois` / só em `antes`
#   resolveram            passaram a resolvido
#   caducaram             passaram a caducado
#   descartaram           passaram a descartado
#   reabriram             estavam em resolvido, descartado ou caducado e estão aberto
#   por_triar abertos resolvidos caducados descartados   totais de `depois`
#   mudou                 1 se algum de novos, sairam, resolveram, caducaram, descartaram ou reabriram é > 0
# Exit 2: argumentos em falta.
[ "$#" = 2 ] || { echo "uso: pendentes-delta.sh <antes.tsv> <depois.tsv>" >&2; exit 2; }
A="$1"; D="$2"
[ -r "$A" ] || A=/dev/null
[ -r "$D" ] || D=/dev/null
awk -F'\t' -v antes_f="$A" '
  BEGIN { while ((getline l < antes_f) > 0) { split(l, c, "\t"); antes[c[1]] = c[2]; na++ } close(antes_f) }
  { agora[$1] = $2; nd++; t[$2]++
    if (!($1 in antes)) novos++
    else if ($2 != antes[$1]) {
      if ($2 == "resolvido") resolveram++
      else if ($2 == "caducado") caducaram++
      else if ($2 == "descartado") descartaram++
      else if ($2 == "aberto" && (antes[$1] == "resolvido" || antes[$1] == "descartado" || antes[$1] == "caducado")) reabriram++
    } }
  END {
    for (i in antes) if (!(i in agora)) sairam++
    m = novos + sairam + resolveram + caducaram + descartaram + reabriram
    printf "antes=%d agora=%d novos=%d sairam=%d resolveram=%d caducaram=%d descartaram=%d reabriram=%d por_triar=%d abertos=%d resolvidos=%d caducados=%d descartados=%d mudou=%d\n",
      na, nd, novos, sairam, resolveram, caducaram, descartaram, reabriram, t["por-triar"], t["aberto"], t["resolvido"], t["caducado"], t["descartado"], (m > 0)
  }' "$D"
