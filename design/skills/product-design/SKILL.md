---
name: product-design
description: "Use this skill ONLY when the user explicitly invokes it by name — 'use product-design', 'invoke product-design', '/product-design', or names the skill directly. A thin conductor that orchestrates Claude's native design stack instead of reinventing design rules: it routes between a mockup mode (one designed surface, rendered to a visible Artifact), a system mode (a product design system materialized into a Claude Design project via design-sync, or a local DESIGN.md without login) and an extract mode (a spec-conforming DESIGN.md from code or an open page). It hands aesthetic direction to the native frontend-design skill, renders visual mockups with the Artifact tool, and builds the component library with the design-sync skill and DesignSync tool. It owns routing, gating, sequencing, a verifiable quality floor, and dependency degradation — never palettes, grids, or surface CSS. Do NOT auto-trigger on generic 'make me a webpage' requests — only on explicit invocation."
---

# product-design

Um **condutor fino** para o design de produto. Não tem regras de design próprias — nenhuma
paleta, nenhum grid, nenhuma surface CSS. Garante que a stack nativa do Claude é usada, na
ordem certa, sempre, e adiciona o que falta: routing, gating, sequenciamento, um quality
floor verificável e degradação de dependências.

A estética vem da skill nativa **`frontend-design`**. O render de mockups vem da tool
**`Artifact`**. O design system vem da skill **`design-sync`** + tool **`DesignSync`**.

## When to trigger

SÓ em invocação explícita: `/product-design`, "use product-design", "invoke product-design",
ou nomeando o skill. Se o utilizador só disser "make me a webpage" / "design this page" sem
nomear, **não triggerar** — tem outro caminho em mente.

## Routing

Decidir entre **mockup mode**, **system mode** e **extract mode** e detetar dependências antes de arrancar.
Regras completas em `references/routing.md`. Resumo: sub-comando explícito ganha; senão,
sinais no brief (URL ou caminho com "extrai/tira/documenta" → extract); se ambíguo, uma
pergunta de confirmação.

## Mockup mode — pipeline

Uma surface designed, renderizada e visível.

1. **Gate & brief** — invocação explícita confirmada. Se subject/audience/job não estiverem
   claros, pinar antes de continuar.
2. **frontend-design** — invocar a skill nativa para obter o token plan + signature + a
   auto-crítica anti-default. Contrato em `references/native-handoffs.md` (→ frontend-design).
   Se houver DESIGN.md, ver `references/native-handoffs.md` (→ frontend-design, com DESIGN.md).
   Se ausente, usar o fallback de plano mínimo (`references/quality-floor.md`), rotulado.
3. **Build** — escrever o HTML self-contained derivado do plano. Todo o valor traça ao plano;
   nada de cores/tamanhos inventados aqui. Com a skill externa `modern-web-guidance`
   disponível, consultá-la antes de escrever o HTML, uma pesquisa por padrão de UI do plano, e
   aplicar guias e fallbacks (só APIs e padrões de plataforma, nunca cores/tamanhos). Contrato
   em `references/native-handoffs.md` (→ modern-web-guidance).
4. **Render** — publicar via `Artifact` (página privada partilhável); reportar o URL.
   Contrato em `references/native-handoffs.md` (→ Artifact). Sem login claude.ai, cair para
   HTML local e dizê-lo.
5. **Quality floor** — aplicar a checklist de `references/quality-floor.md`; screenshot +
   auto-crítica se possível; reportar compromissos.

## System mode — pipeline

Um design system do produto: tokens + biblioteca de componentes, num Claude Design project.
Com login claude.ai + design scopes: pipeline completo abaixo. **Sem autorização
`DesignSync`**: saída local (passos 1–2 e depois "Saída local"), sem falhar.

1. **Gate & brief** — produto, âmbito, que surfaces/componentes importam.
2. **frontend-design** — invocar a skill nativa uma vez para a linguagem do produto: tokens
   (Type/Colors/Spacing) + signature. Contrato em `references/native-handoffs.md`.
3. **Resolver o Claude Design project** — `DesignSync list_projects` → escolher ou
   `create_project`; confirmar `type: PROJECT_TYPE_DESIGN_SYSTEM` com `get_project`. Sem
   autorização → saída local (abaixo).
4. **Materializar** — delegar ao `design-sync`: foundation cards (tokens) primeiro, depois
   componentes um de cada vez, cada preview com marcador `@dsCard`. Aplicar o quality floor
   (`references/quality-floor.md`) por componente. Respeitar a ordem list/read →
   finalize_plan → write/delete.
5. **Validar** — gate `.render-check.json` (total/bad/thin/variants-identical); reportar o
   delta.

### Saída local (sem autorização DesignSync)

Depois dos passos 1–2 (brief + `frontend-design`), em vez dos passos 3–5:

- Escrever o plano de tokens como `DESIGN.md` conforme a spec (ordem de secções, YAML com
  `version: alpha`, regras de `omitted`, de destino e de lint de `references/extract.md`
  passos 4–6; a regra "só valores observados" não se aplica: cada token traça ao plano da
  `frontend-design`). Nunca sobrescrever um `DESIGN.md` existente: escrever `DESIGN.proposed.md` + diff
  (resto em `extract.md` passo 5).
- Componentes: só em `## Components` e `components:` com referências a tokens; sem HTML de
  componentes nesta fase.
- Reportar: "sem Claude Design project — DESIGN.md local; `/design-login` para a biblioteca de
  componentes", mais o resultado do lint.

## Extract mode — pipeline

Gera um `DESIGN.md` conforme a spec a partir de código (caminho) ou de uma página aberta no
Chrome (URL, via `chrome-live`). Não desenha nada: só valores observados, com origem anotada.
Procedimento completo em `references/extract.md`.

1. **Fonte** — caminho → código; URL → `chrome-live` read-only (sem ele, a fonte ao vivo fica
   indisponível, diz-se, e propõe-se o código).
2. **Recolha e fusão** — por categoria da spec; quase-iguais fundidos por papel, com contagem.
3. **Escrever** — pela ordem da spec; sem evidência → `omitted` com `reason`.
4. **Destino e lint** — nunca sobrescrever um `DESIGN.md` existente (`DESIGN.extracted.md` + diff); lint no ficheiro a entregar; erros persistentes → só `DESIGN.extracted.md` (se já existir, passo 5 de `extract.md`), "não passa o lint".

## Dependências (degradação)

- `frontend-design`: soft — sem ela, plano mínimo rotulado.
- `DESIGN.md` + lint (mockup mode): soft — sem DESIGN.md, comportamento inalterado; sem lint,
  tokens do YAML e contraste à mão, dito no relatório. Detalhe em `references/routing.md`.
- `modern-web-guidance` (skill externa): soft no mockup mode — sem ela, o mockup segue como na
  1.2.0 e diz "modern-web-guidance não disponível".
- `chrome-live` (prumo-devkit): soft, só a fonte ao vivo do extract mode — sem ele, a fonte
  código continua.
- `Artifact` (login claude.ai): soft no mockup mode — sem login, HTML local.
- `design-sync`/`DesignSync` (login + design scopes): soft no system mode — sem autorização,
  `DESIGN.md` local rotulado e `/design-login` para a biblioteca de componentes.

Nunca falhar duro.

## O que este skill NÃO faz

- Não define paletas, grids nem surface CSS — isso é da `frontend-design` e das tools nativas.
- No extract mode, não inventa valores nem sobrescreve um `DESIGN.md` existente.
- Não gera `.pptx`/`.pdf`/`.mp4`.
- Não auto-triggera.
