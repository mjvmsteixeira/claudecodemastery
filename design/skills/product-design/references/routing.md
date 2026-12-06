# Routing e dependências

## Decisão de modo

Três modos. Decidir por esta ordem:

1. **Sub-comando explícito** — `/product-design mockup ...`, `/product-design system ...` ou
   `/product-design extract ...`, ou o utilizador diz "mockup mode" / "system mode" /
   "extract mode". Respeitar.
2. **Sinais no brief** — se não houver sub-comando:
   - → **mockup mode**: "página", "landing", "deck", "slide", "poster", "pricing screen",
     "mockup de X", "desenha-me o ecrã de Y". Uma superfície, um artefacto.
   - → **system mode**: "design system", "biblioteca de componentes", "component library",
     "tokens", "brand", "linguagem visual do produto", "kit de UI". Um sistema reutilizável.
   - → **extract mode**: um caminho ou URL no pedido com o verbo "extrai", "tira",
     "documenta" ou "mapeia" aplicado ao design ("extrai o design deste site", "documenta o
     design de ./app", "tira os tokens de http://localhost:8000"). Produz um `DESIGN.md`
     a partir do que já existe; não desenha nada novo. Procedimento em `references/extract.md`.
3. **Ambíguo** — se os sinais não decidirem, fazer UMA pergunta de confirmação antes de
   arrancar (não adivinhar): "Queres um mockup único desta surface, ou o design system do
   produto (tokens + componentes)?" Pedidos como "o design deste site" **sem** URL nem
   caminho perguntam extract vs mockup ("Extraio o design que já existe para um DESIGN.md,
   ou desenho um mockup novo?"). Com URL ou repo e verbo de extracção, não perguntar:
   extract.

## Deteção de dependências

Correr no arranque, antes do pipeline. Reportar o que se detetou em uma linha.

### frontend-design (skill nativa) — soft nos modos mockup e system

A skill `frontend-design` é a fonte da direção estética. Tentar invocá-la via Skill tool.
Se não estiver disponível no ambiente (não instalada), **não falhar**: avisar
("frontend-design não disponível — uso um plano de tokens mínimo, resultado menos
distintivo") e seguir com o fallback da Task 3 (plano mínimo, claramente rotulado).

### modern-web-guidance (skill externa) — soft, só no mockup mode

Detectar se a skill `modern-web-guidance` está disponível (Skill tool). Se não estiver, **não
falhar**: dizer "modern-web-guidance não disponível" na linha de dependências e seguir como na
1.2.0. Instalação: `/plugin marketplace add GoogleChrome/modern-web-guidance` e
`/plugin install modern-web-guidance@googlechrome`. Contrato em `native-handoffs.md`
(→ modern-web-guidance).

### DESIGN.md do projecto — soft

Só no mockup mode. Descobrir: `DESIGN.md` na raiz do projecto; senão
`find . -maxdepth 4 -name DESIGN.md -not -path '*/node_modules/*'`. Com vários (monorepo), usar o
da raiz; sem raiz, listar os encontrados e usar o mais próximo do directório de trabalho; se empatar, perguntar. Dizer qual foi
usado. Se existir, correr o lint (read-only — o `product-design` nunca escreve nem corrige o
`DESIGN.md`):

```bash
W="${CLAUDE_PLUGIN_ROOT:-}/skills/product-design/scripts/design-md-lint.sh"
[ -f "$W" ] || W="$(find ~/.claude/plugins/cache -path '*/prumo-design/*/skills/product-design/scripts/design-md-lint.sh' 2>/dev/null | sort -V | tail -1)"
bash "${W:-design-md-lint.sh-não-encontrado}" <DESIGN.md>
```

Wrapper não encontrado, ou qualquer exit diferente de 0/1/2, conta como exit 3.

- exit 0: tokens (front matter YAML) e findings disponíveis; seguir.
- exit 1 (`summary.errors > 0`, ex.: `broken-ref`): **não construir sobre tokens partidos**.
  Reportar os erros e perguntar: seguir com o plano da `frontend-design` (ignorando o
  DESIGN.md) ou corrigir primeiro? Esperar resposta. Se a escolha for seguir com a
  `frontend-design`, o fluxo é o da 1.0.0: sem restrições fixas, o ponto 4 do quality floor
  traça ao plano da `frontend-design` e o ponto 5 é manual; o ramo "com DESIGN.md" de
  `native-handoffs.md` fica desligado. O relatório diz que o DESIGN.md foi ignorado por erros
  no lint.
- exit 3: seguir com os tokens do YAML, sem lint; dizer "lint do DESIGN.md não correu: <razão>",
  nunca "DESIGN.md sem problemas".
- exit 2 (ficheiro inexistente ou ilegível): sem lint e sem ler tokens à mão; seguir como sem
  DESIGN.md e dizê-lo no relatório.
- Sem DESIGN.md: comportamento inalterado.

A linha de dependências do arranque inclui
`DESIGN.md: <caminho> (lint: N erros, M avisos | não correu: razão | ausente)`.

### chrome-live (prumo-devkit) — soft, só a fonte ao vivo do extract mode

Só no extract mode com URL ou tab. Procurar o guard:

```bash
GUARD="$(find ~/.claude/plugins/cache -path '*/prumo-devkit/*/skills/chrome-live/scripts/cdp-guard.sh' 2>/dev/null | sort -V | tail -1)"
```

Sem guard, ou sem Chrome com remote-debugging: dizer "chrome-live indisponível — fonte ao
vivo não disponível" e propor a fonte código; nunca falhar. Só verbos read-only
(`list`, `html`, `snap`, `shot`); `eval` e outros activos só com autorização
explícita do utilizador. A linha de dependências do arranque inclui
`chrome-live: <caminho do guard | indisponível>` quando a fonte é ao vivo.

### Artifact (login claude.ai) — soft no mockup mode

O render de mockup usa a tool `Artifact`. Se a publicação falhar por falta de login
claude.ai, cair para ficheiro HTML local (`${WORKSPACE:-$PWD}/<nome>.html`) e dizê-lo
explicitamente ("sem login claude.ai — gravei HTML local, sem página partilhável").

### design-sync / DesignSync (login + design scopes) — soft no system mode

Só relevante no system mode. Sem autorização claude.ai/design, o system mode entrega um
`DESIGN.md` local (passos 1–2 + "Saída local" no `SKILL.md`), rotulado "sem Claude Design
project — DESIGN.md local", e indica `/design-login` para a biblioteca de componentes.

## Princípio

Nunca falhar duro: há sempre um caminho para entregar algo (Artifact, ficheiro HTML local ou
`DESIGN.md` local).
