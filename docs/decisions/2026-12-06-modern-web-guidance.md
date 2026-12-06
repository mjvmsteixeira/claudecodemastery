# 2026-12-06 · Modern Web Guidance nos plugins devkit e design

- **Estado:** em vigor.
- **Origem:** fase 4b da integração de guias de plataforma (`code-quality` do devkit e `product-design` do design), decisões D1 a D4, fechadas a 2026-12-06.
- **Onde se cita:** os planos e o código referem estas decisões pelo id (`D1`, `D2`, …). O id não muda.

## Decisões

**D1 · Consumir, não vendorar.** Os guias de plataforma web vêm do projecto Modern Web Guidance, consumido como plugin/skill oficial (`modern-web-guidance@googlechrome`) e como CLI publicada. Não se copia código, guias nem skills; o wrapper e as instruções são escritos de raiz. Dependência soft em ambos os plugins: sem skill, `npx` ou rede, o trabalho segue e o relatório diz "modern-web-guidance não disponível".

**D2 · CLI com versão fixa.** A CLI é chamada por `npx` com a versão `modern-web-guidance@1.0.3`, fixada numa constante do wrapper (`mwg-legacy-scan.sh`). Nunca `latest`, no mesmo critério do D2 do DESIGN.md.

**D3 · Só `legacy-scan` read-only no audit.** O `code-quality` corre apenas `legacy-scan … --json`. Nunca o fluxo "Modernize", que edita ficheiros. Os findings passam pela verificação `keepWhen`/`dropWhen` da ferramenta e o relatório conta os descartados e diz que o scan cobre cerca de 20% do catálogo de guias.

**D4 · `modern-web` fora do score.** O scope `modern-web` é uma secção informativa (severidade info/média): reportada fora do total, nunca o move, e em `--ci` nunca altera o exit code. A regra vive em `devkit/shared/scoring.md` e `devkit/shared/ci-mode.md`.

## Fronteira do `product-design`

A `modern-web-guidance` decide APIs e padrões de plataforma (ex.: `<dialog>` em vez de div, atributos de autofill), nunca cores nem tamanhos, que continuam a vir do DESIGN.md ou da `frontend-design`. Um guia que recomende uma feature com suporte insuficiente aplica-se com o fallback do próprio guia; a feature não se remove.
