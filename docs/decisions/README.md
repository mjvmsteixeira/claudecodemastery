# Registo de decisões — marketplace prumo

O que ficou decidido neste repositório e ainda vale. É o registo de facto: quando uma conversa, um plano ou uma memória diz outra coisa, vale o que está aqui.

## O que entra

- Decisões de desenho ou de processo que condicionam trabalho futuro e que alguém vai precisar de citar.
- Uma decisão por ficheiro, ou um conjunto numerado quando nasceram juntas (`D1`…`Dn`).

Não entram planos de implementação, specs em curso nem notas de sessão. Esses ficam em `docs/` local, fora do git.

## Como registar

1. Criar `AAAA-MM-DD-<assunto>.md` nesta pasta, com estado, origem e o texto da decisão.
2. Acrescentar a linha ao índice abaixo.
3. Uma decisão que muda não se reescreve: acrescenta-se à secção «Alterações posteriores» do ficheiro, com a data.

Este repositório é público. Antes de promover uma decisão, retirar o que identifique a organização de uma instalação concreta (hosts, nomes de produto, referências internas).

## Índice

| Data | Decisões | Estado | Ficheiro |
|---|---|---|---|
| 2026-10-14 | prumo-guard e guardrails do loop autónomo (D1–D15) | em vigor, com alterações | [2026-10-14-prumo-guard.md](2026-10-14-prumo-guard.md) |
| 2026-12-06 | DESIGN.md como formato de identidade visual nos plugins devkit e design (D1–D5) | em vigor, com alterações | [2026-12-06-design-md.md](2026-12-06-design-md.md) |
| 2026-12-06 | Verificação activa de acessibilidade no `ux-audit` do devkit (D1–D3) | em vigor | [2026-12-06-a11y-activo.md](2026-12-06-a11y-activo.md) |
| 2026-12-06 | Modern Web Guidance nos plugins devkit e design (D1–D4) | em vigor | [2026-12-06-modern-web-guidance.md](2026-12-06-modern-web-guidance.md) |

## Por promover

Decisões que existem só em `docs/` local (não versionado) à data de 2026-12-06. Estão listadas para não se perderem; o conteúdo ainda não foi revisto para publicação.

| Origem (em `docs/`, local) | O que contém |
|---|---|
| `roadmap/2026-07-06-ai-features/` | decisão «avançar a sério» das fases 01 a 09 e o estado de cada uma |
| `superpowers/2026-10-14-decisoes-prumo-2026.10.0.md` | decisões do utilizador e do controlador durante a release `prumo-2026.10.0` |
| `superpowers/specs/2026-07-06-fase02-guardrails-semanticos-design.md` | decisões fechadas no brainstorming |
| `superpowers/specs/2026-07-06-fase03-telemetria-guardrails-design.md` | decisões fechadas no brainstorming |
| `superpowers/specs/2026-07-07-fase04-feedback-audit-design.md` | decisões fechadas no brainstorming |
| `superpowers/specs/2026-07-12-security-scan-v2-design.md` | decisões fechadas no desenho aprovado |
| `superpowers/specs/2026-10-24-prumo-guard-painel-consumo-design.md` | decisões do revisor de construção |
| `superpowers/specs/2026-10-24-prumo-guard-tier-user-design.md` | decisões, e decisões do revisor de construção |
| `superpowers/specs/2026-05-14-*` e `2026-05-19-*` | decisões fixadas no brainstorming, anteriores ao rebranding para prumo |
