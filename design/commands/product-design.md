---
name: product-design
description: Conduz o design de um produto invocando a stack nativa do Claude (frontend-design + Artifact + design-sync). Três modos — mockup (uma surface designed renderizada), system (design system do produto) e extract (DESIGN.md a partir de código ou de uma página aberta). Wrapper que invoca a skill product-design explicitamente.
allowed-tools: Read, Write, Bash
argument-hint: "[mockup|system|extract] <brief|caminho|URL>"
---

# /product-design `[mockup|system|extract]` `<brief|caminho|URL>`

Invoca a skill `product-design` — condutor fino que orquestra a stack nativa de design do
Claude (não reimplementa regras de design).

## Argumentos

- `[mockup|system|extract]` (opcional) — força o modo. Sem ele, o skill infere do brief; se ambíguo,
  pergunta antes de arrancar.
- `<brief|caminho|URL>` (obrigatório) — o que se quer (ex.: "mockup landing page para SaaS de billing",
  "system design tokens + componentes para o produto X", "extract ./site", "extract http://localhost:8000").

Sem modo nem brief, perguntar antes de produzir seja o que for.

## Passo 1 — Carregar a skill

Ler `${CLAUDE_PLUGIN_ROOT}/skills/product-design/SKILL.md` e seguir **exactamente** o
workflow (routing → pipeline do modo → quality floor).

## Passo 2 — Seguir o pipeline do modo

- **mockup**: gate → frontend-design → build → Artifact (fallback HTML local) → quality floor.
- **extract**: fonte (código ou chrome-live) → recolha → DESIGN.md → lint → destino sem sobrescrever.
- **system**: gate → frontend-design → Claude Design project → design-sync → validação (sem autorização DesignSync: `DESIGN.md` local + `/design-login`).

Detalhe de cada handoff em `${CLAUDE_PLUGIN_ROOT}/skills/product-design/references/native-handoffs.md`.

## Notas

- Wrapper fino — toda a lógica vive no SKILL.md. Não duplicar.
- Em Claude Code o utilizador vê ficheiros locais diretamente no filesystem.
