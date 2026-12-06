# Routing e dependências

## Decisão de modo

Dois modos. Decidir por esta ordem:

1. **Sub-comando explícito** — `/product-design mockup ...` ou `/product-design system ...`,
   ou o utilizador diz "mockup mode" / "system mode". Respeitar.
2. **Sinais no brief** — se não houver sub-comando:
   - → **mockup mode**: "página", "landing", "deck", "slide", "poster", "pricing screen",
     "mockup de X", "desenha-me o ecrã de Y". Uma superfície, um artefacto.
   - → **system mode**: "design system", "biblioteca de componentes", "component library",
     "tokens", "brand", "linguagem visual do produto", "kit de UI". Um sistema reutilizável.
3. **Ambíguo** — se os sinais não decidirem, fazer UMA pergunta de confirmação antes de
   arrancar (não adivinhar): "Queres um mockup único desta surface, ou o design system do
   produto (tokens + componentes)?"

## Deteção de dependências

Correr no arranque, antes do pipeline. Reportar o que se detetou em uma linha.

### frontend-design (skill nativa) — soft em ambos os modos

A skill `frontend-design` é a fonte da direção estética. Tentar invocá-la via Skill tool.
Se não estiver disponível no ambiente (não instalada), **não falhar**: avisar
("frontend-design não disponível — uso um plano de tokens mínimo, resultado menos
distintivo") e seguir com o fallback da Task 3 (plano mínimo, claramente rotulado).

### DESIGN.md do projecto — soft

Só no mockup mode. Descobrir: `DESIGN.md` na raiz do projecto; senão
`find . -maxdepth 4 -name DESIGN.md -not -path '*/node_modules/*'`. Com vários (monorepo), usar o
da raiz; sem raiz, listar os encontrados e usar o mais próximo do scope do brief. Dizer qual foi
usado. Se existir, correr o lint (read-only — o `product-design` nunca escreve nem corrige o
`DESIGN.md`):

```bash
W="${CLAUDE_PLUGIN_ROOT:-}/skills/product-design/scripts/design-md-lint.sh"
[ -f "$W" ] || W="$(find ~/.claude/plugins/cache -path '*/prumo-design/*/skills/product-design/scripts/design-md-lint.sh' 2>/dev/null | sort -V | tail -1)"
[ -n "$W" ] && bash "$W" <DESIGN.md>
```

Wrapper não encontrado, ou qualquer exit diferente de 0/1/2, conta como exit 3.

- exit 0: tokens (front matter YAML) e findings disponíveis; seguir.
- exit 1 (`summary.errors > 0`, ex.: `broken-ref`): **não construir sobre tokens partidos**.
  Reportar os erros e perguntar: seguir com o plano da `frontend-design` (ignorando o
  DESIGN.md) ou corrigir primeiro? Esperar resposta.
- exit 3: seguir com os tokens do YAML, sem lint; dizer "lint do DESIGN.md não correu: <razão>",
  nunca "DESIGN.md sem problemas".
- exit 2 (ficheiro ilegível): sem tokens nem lint; seguir como sem DESIGN.md e dizê-lo.
- Sem DESIGN.md: comportamento inalterado.

A linha de dependências do arranque inclui
`DESIGN.md: <caminho> (lint: N erros, M avisos | não correu: razão | ausente)`.

### Artifact (login claude.ai) — soft no mockup mode

O render de mockup usa a tool `Artifact`. Se a publicação falhar por falta de login
claude.ai, cair para ficheiro HTML local (`${WORKSPACE:-$PWD}/<nome>.html`) e dizê-lo
explicitamente ("sem login claude.ai — gravei HTML local, sem página partilhável").

### design-sync / DesignSync (login + design scopes) — hard no system mode

Só relevante no system mode (Fase 3). Sem autorização claude.ai/design, o system mode fica
indisponível — parar com instrução `/design-login`. Documentado na Fase 3.

## Princípio

Nunca falhar duro no mockup mode: há sempre um caminho para entregar algo (Artifact ou
ficheiro local). Falhar cedo e claro só no system mode quando a autorização claude.ai/design
falta.
