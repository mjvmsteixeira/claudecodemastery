---
name: ux-audit
description: Auditoria de UX/UI do projecto actual — acessibilidade (WCAG 2.1 AA), usabilidade (10 heurísticas de Nielsen), responsividade, qualidade de componentes e conformidade com o design system. Detecta o framework (React, Vue, Angular, Svelte, Astro, Next, Nuxt, HTML estático, React Native) e o styling. Dispara em "audita a UX", "ux audit", "acessibilidade", "WCAG", "a11y", "isto é responsivo?", "revê o design system", "usabilidade". Aplica regras de rules/audit/ux.md se existir. NÃO confundir com auditoria de qualidade de código (skill code-quality) — esta foca a camada de interface.
---

# ux-audit

Auditoria de UX/UI — acessibilidade, usabilidade, responsividade, design system.

## Trigger

- `/ux-audit [flags]`
- `"audita a UX disto"`, `"acessibilidade"`, `"WCAG"`, `"isto é responsivo?"`, `"revê o design system"`

## Parâmetros (passados pelo command ou inferidos do pedido)

- `scope` — um ou mais de `a11y|usability|responsive|design-system|components`. Default: todos.
- `ci` — modo CI. Ver `${CLAUDE_PLUGIN_ROOT}/shared/ci-mode.md`. Default: off.
- `export-report` — gravar relatório. Ver `${CLAUDE_PLUGIN_ROOT}/shared/report-format.md`.

## Metodologia

### 1. Detectar framework e stack UI

Framework: `react`/`*.tsx` (React), `vue`/`*.vue` (Vue), `angular.json` (Angular),
`svelte` (Svelte), `solid-js` (Solid), `astro.config.*` (Astro), `next.config.*` (Next),
`nuxt.config.*` (Nuxt), `*.html` no root sem SPA (HTML estático), `react-native` (RN).
Styling: `tailwind.config.*` (Tailwind), `*.module.css` (CSS Modules), `styled-components`,
`@emotion/*`, `@mui/*`, `@chakra-ui/*`, `components/ui/` + Radix (shadcn/ui), `@mantine/*`,
`bootstrap`, inline `style=` predominante (CSS-in-JS custom).

Se não houver framework de UI nem `*.html`, informar que o `ux-audit` não se aplica e parar.

### 2. Carregar regras do projecto

**DESIGN.md** ([spec `alpha`](https://github.com/google-labs-code/design.md/blob/main/docs/spec.md)).
Descobrir: `DESIGN.md` na raiz do projecto; senão
`find . -maxdepth 4 -name DESIGN.md -not -path '*/node_modules/*'`. Com vários (monorepo), usar o
da raiz; sem raiz, listar os encontrados e usar o mais próximo do directório auditado (o directório de trabalho); se empatar, perguntar. Dizer no
relatório qual foi usado. Se existir, correr o lint (read-only — o `ux-audit` nunca escreve nem
corrige o `DESIGN.md`):

```bash
W="${CLAUDE_PLUGIN_ROOT:-}/skills/ux-audit/scripts/design-md-lint.sh"
[ -f "$W" ] || W="$(find ~/.claude/plugins/cache -path '*/prumo-devkit/*/skills/ux-audit/scripts/design-md-lint.sh' 2>/dev/null | sort -V | tail -1)"
bash "${W:-design-md-lint.sh-não-encontrado}" <DESIGN.md>
```

Wrapper não encontrado, ou qualquer exit diferente de 0/1/2, conta como exit 3.

- exit 0 ou 1: tokens (front matter YAML) e findings do lint disponíveis. Os `warning` de
  `section-order`/`unknown-key` não bloqueiam; os tokens continuam a ser usados.
- exit 3: seguir sem lint e dizê-lo no relatório ("lint do DESIGN.md não correu: <razão>"),
  nunca "DESIGN.md sem problemas". Os tokens lidos directamente do YAML do DESIGN.md continuam
  a alimentar o agente `design-system`.
- exit 2 (ficheiro ilegível): sem tokens nem lint; dizê-lo no relatório.
- O lint só verifica contraste nos pares `backgroundColor`/`textColor` de `components`. Sem
  `components`, o relatório não diz "contraste OK": diz que o lint não cobriu contraste e o
  agente `a11y` verifica no código.

Depois, se existir `rules/audit/ux.md` na raiz do projecto auditado, ler e incorporar (design
tokens, componentes canónicos, padrões obrigatórios, brand guidelines, limites de
qualidade). Se `DESIGN.md` e `rules/audit/ux.md` divergirem num token, reportar a divergência
como finding (`design-system`, severidade média) em vez de escolher um. Sem nenhum dos dois,
prosseguir só com o baseline universal. (o devkit não empacota templates de rules nem oferece criá-los — ver devkit/CLAUDE.md)

### 3. Carregar references conforme o scope e lançar agentes paralelos

| Scope | Reference | Agente |
|-------|-----------|--------|
| `a11y` | `references/wcag.md` | Acessibilidade WCAG 2.1 AA |
| `usability` | `references/usability.md` | Heurísticas de Nielsen |
| `responsive` | `references/responsive.md` | Responsividade + breakpoints do projecto |
| `design-system` / `components` | `references/design-system.md` | Qualidade de componentes + design system |

Lançar um agente por scope activo, em paralelo. Com DESIGN.md:

- O agente `design-system` recebe o bloco de tokens do DESIGN.md e os findings `broken-ref`,
  `orphaned-tokens` e `missing-*` do lint.
- O agente `a11y` recebe os findings `contrast-ratio` do lint.
- Findings vindos do lint levam a origem "lint DESIGN.md".

### 3b. Verificação ao vivo (opcional, via `chrome-live`)

Se a skill `chrome-live` estiver disponível (`cdp.mjs` vendorado no `prumo-devkit`) **e**
houver uma tab relevante aberta no Chrome, enriquecer os findings com o **DOM renderizado
real** em vez de só inferir do código. Aditivo — sem Chrome/tab, ignorar e seguir estático.

```bash
GUARD="$(find ~/.claude/plugins/cache -path '*/prumo-devkit/*/skills/chrome-live/scripts/cdp-guard.sh' -print -quit 2>/dev/null)"
[ -n "$GUARD" ] && bash "$GUARD" list   # escolher o targetId da página a auditar
```

Usar **só verbos read-only** (`snap`, `shot`, `html`) — receitas em
`chrome-live/references/verbs.md`: `snap` confirma landmarks/headings/labels reais, `shot`
dá evidência de contraste/overflow/estado vazio. Emular viewport para responsividade exige
verbo **active** (gateado) — só com autorização explícita; senão ficar pelo viewport actual.
Marcar no relatório que o sinal veio de verificação ao vivo (e de que URL/tab).

### 3c. Verificação activa (opt-in, via `chrome-live`)

Só com o scope `a11y`, a skill `chrome-live` disponível **e** uma tab relevante aberta (como 3b).
Corre cinco sondas de JS no DOM renderizado (áreas de toque, ordem de foco por Tab, campos sem
nome acessível, globais da página, contraste). Usa os verbos **active** `eval`/`evalraw`, por isso
nunca corre sem consentimento. Protocolo completo, comandos e leitura dos resultados em
`references/a11y-activo.md` (carregar ao entrar neste passo).

1. Resolver as sondas como o wrapper do passo 2; sem directório, o 3c fica indisponível e o relatório di-lo:

```bash
P="${CLAUDE_PLUGIN_ROOT:-}/skills/ux-audit/probes"
[ -d "$P" ] || P="$(find ~/.claude/plugins/cache -path '*/prumo-devkit/*/skills/ux-audit/probes' -type d 2>/dev/null | sort -V | tail -1)"
```

2. Dizer ao utilizador que sondas correm (só lêem o DOM), em que tab/URL, e que a sonda de foco
   move o foco com Tab (devolve-o ao `<body>` no fim). Pedir "sim" explícito.
3. Em modo `prod`, lembrar que o guard exige `PRUMO_CHROME_LIVE_ACTIVE=1`; a skill diz-o ao
   utilizador e nunca o exporta por ele.
4. Com "sim": `bash "$GUARD" eval <t> "$(cat "$P/<sonda>.js")"` por sonda; o Tab usa `evalraw`
   (ver a reference).
5. Utilizador diz "não", modo `prod` sem `PRUMO_CHROME_LIVE_ACTIVE`, ou o guard bloqueia (incluindo
   contexto de audit sem `PRUMO_AUDIT_APPLY=1`): reportar "verificação activa não corrida: <razão>"
   e seguir só com estático e read-only.
6. `eval` não entra em iframes cross-origin: o relatório diz que o conteúdo desses iframes não foi verificado.

Findings levam a origem "verificação activa (chrome-live, <URL>)".

### 4. Scoring

Score por dimensão e total conforme `${CLAUDE_PLUGIN_ROOT}/shared/scoring.md`.
Para `design-system`, reportar adicionalmente a % de compliance (violations / componentes verificados).

### 5. Relatório

- Modo interactivo: estrutura de `${CLAUDE_PLUGIN_ROOT}/shared/report-format.md`.
- Modo `ci`: comportamento de `${CLAUDE_PLUGIN_ROOT}/shared/ci-mode.md` — JSON, exit code
  por severidade, sem auto-fix.
- Com `export-report`: gravar em `docs/ux/UX_REPORT_<YYYY-MM-DD>.md`.

### 6. Correcções

**Antes de aplicar qualquer correcção, executar os gates de
`${CLAUDE_PLUGIN_ROOT}/shared/safe-apply.md`** (modo, sample-detection, acções
destrutivas).

Fora de `ci`: depois do relatório, perguntar "Queres que corrija os CRITICAL e HIGH?
[s/n/seleccionar]" (default: `n`). Correcções autónomas seguras (não cobertas pelo Gate
3): `aria-label`, `htmlFor`, headers semânticos, `alt=""`. Alterações de copy/idioma e
mudanças visuais exigem aprovação. Em `ci`: nunca corrigir.
