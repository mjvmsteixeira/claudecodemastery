# Extract mode — procedimento

Produz um `DESIGN.md` conforme a spec a partir de código ou de uma página aberta no Chrome.
Regra de fundo: **só valores observados**. Um token entra se aparece na fonte com a origem
anotada; o que não tem evidência não se preenche por plausibilidade.

## 1. Fonte

- **Caminho** (ficheiro ou pasta) → fonte código. Ler os ficheiros; é o caminho por defeito.
- **URL ou tab aberta** → fonte ao vivo, só com `chrome-live`. Procurar o guard:

  ```bash
  GUARD="$(find ~/.claude/plugins/cache -path '*/prumo-devkit/*/skills/chrome-live/scripts/cdp-guard.sh' 2>/dev/null | sort -V | tail -1)"
  [ -n "$GUARD" ] && bash "$GUARD" list || echo "chrome-live indisponível"
  ```

  Se o URL pedido não está aberto em nenhuma tab, pedir ao utilizador que o abra; nunca usar
  `open`/`nav` (verbos activos) para isso.

  Sem guard ou sem Chrome com remote-debugging: dizer "chrome-live indisponível — fonte ao
  vivo não disponível" e propor a fonte código (caminho do repo). Não inventar a página.
  Com guard: escolher o `targetId` do URL pedido, depois só estes quatro verbos read-only:
  `list`, `html`, `snap`, `shot`. Para o markup: `html <t>` para o markup e as `<link rel=stylesheet>`; `curl -s` **apenas** a essas
  stylesheets, tal como a página aberta as liga (domínios de terceiros que a página não liga
  ficam de fora); `shot <t>` para conferir cores e tipografia com o que se vê.
- **CSS inline ou CSS-in-JS sem stylesheet** (o `html` não mostra as regras): declarar a
  lacuna ("estilos geridos por JS, não visíveis nas stylesheets") e pedir autorização para um
  `eval` que leia os `getComputedStyle`, dizendo o JS e a tab. Sem "sim", a lacuna fica no
  relatório e as secções afectadas vão para `omitted`. Nunca adivinhar o valor.

## 2. Recolha

Percorrer a spec por categoria e anotar cada valor com a origem: `ficheiro:linha` ou o URL
da stylesheet.

- **Cores**: paleta, papéis (texto, fundo, borda, acento), estados de erro/sucesso.
- **Tipografia**: famílias, tamanhos, pesos, `line-height`, `letter-spacing`.
- **Espaçamento e layout**: escala, larguras máximas, grelha.
- **Raios** (`rounded`), **sombras** (elevação), **transições** (motion). Com o lint 0.4.0, o
  Motion escreve-se só como prosa na secção "Motion" (sem bloco `motion:` no YAML, que gera
  `token-like-ignored`), coerente com a regra de `omitted` do passo 4.
- **Componentes**: botão, input, cartão; só as propriedades que a spec admite
  (`backgroundColor`, `textColor`, `typography`, `rounded`, `padding`, `size`, `height`, `width`).

## 3. Fusão de quase-iguais

Cinzentos e outros valores quase iguais são agrupados por papel (texto, fundo, borda), não
copiados um a um.

- Fundir só valores do **mesmo papel** (texto, fundo ou borda) cuja diferença máxima por
  canal RGB (0-255) seja ≤ 8 entre todos os membros do grupo. Valores de papéis diferentes
  nunca se fundem. Ex.: `#F1F1F1` a `#F5F5F5` (diferença 4) fundem-se.
- Um valor repetido em ≥ 3 sítios do mesmo papel reforça a contagem desse valor dentro do
  grupo (para escolher o mais frequente); nunca alarga o limite de diferença RGB ≤ 8.
- Um token por papel e grupo. Escolher o valor mais frequente; em empate, o valor do meio
  (ordenado por luminosidade, o da posição central).
- Anotar a fusão na prosa: "5 variantes (#F1F1F1 a #F5F5F5, `styles.css:31-35`) fundidas num
  token". Nunca criar dezenas de tokens para variantes do mesmo papel.

## 4. Escrever pela ordem da spec

Front matter YAML com `version: alpha` e `name`; depois, só os `##` que têm evidência, nesta
ordem: Overview, Colors, Typography, Layout, Elevation & Depth, Shapes, Motion, Voice &
Content Strategy, Components, Do's and Don'ts.

- Raio: um único raio observado vira `rounded.md`; com vários, ordenar por tamanho
  (`sm`, `md`, `lg`, `xl`) e `full` para 9999px ou 50%.
- Papéis de paleta não observados (`secondary`, `tertiary`, …) não se criam.
- Componentes: `<componente>-<variante>`, p. ex. `button-primary` para o botão principal.
- Nomes de token da spec: `primary`, `secondary`, `neutral`, `surface`, `on-surface`,
  `headline-lg`, `body-md`, `label-md`; raios `sm`, `md`, `lg`.
- Referências `{colors.primary}` nos `components`.
- Secção sem evidência: em `omitted:` com `{section, reason}` quando a secção é uma das cinco
  que o lint aceita (`colors`, `typography`, `spacing`, `rounded`, `components`). Para as
  outras (elevação, motion, voz, do's and don'ts), não escrever a secção e dizê-lo no
  Overview. Um `section` fora das cinco gera o aviso `unknown-omission` no lint 0.4.0.
- Cada valor tem a sua origem na prosa da secção. Português europeu.

## 5. Destino (nunca sobrescrever)

Decidir o ficheiro antes do lint, para o lint correr sobre o que vai ser entregue.

- Sem `DESIGN.md` no destino (por defeito, a raiz do directório de trabalho): `DESIGN.md`.
- Com `DESIGN.md` existente: não tocar. Escrever `DESIGN.extracted.md` (no modo system, com
  tokens da `frontend-design`, `DESIGN.proposed.md`) e, depois do lint, mostrar o diff. Se esse
  ficheiro já existir (pode ter edições do utilizador), perguntar antes de sobrescrever ou
  escrever `DESIGN.extracted.<AAAA-MM-DD>.md`; nunca sobrescrever em silêncio:

  ```bash
  npx -y @google/design.md@0.4.0 diff DESIGN.md DESIGN.extracted.md
  ```

  Sem `npx` ou sem rede, dizê-lo e apontar os dois ficheiros. A decisão de substituir é do
  utilizador.

## 6. Lint

Resolver o wrapper como em `references/routing.md` (secção "DESIGN.md do projecto") e correr
sobre o ficheiro do passo 5:

```bash
bash "${W:-design-md-lint.sh-não-encontrado}" <ficheiro>
```

- exit 0: entregar; avisos listam-se no relatório.
- exit 1: corrigir os erros e voltar a correr, no máximo 2 voltas. Se persistirem, **nunca
  entregar como `DESIGN.md`**: gravar como `DESIGN.extracted.md` — no modo system,
  `DESIGN.proposed.md` — (ou renomear para esse nome; se já existir, aplica-se a regra do passo 5), com a nota "não passa o lint" no topo da prosa e os erros listados, e reportar.
- exit 2 ou 3: entregar sem lint e dizer "lint do DESIGN.md não correu: <razão>".

Relatório: fonte usada, ficheiro escrito, nº de tokens por categoria, fusões feitas,
lacunas e secções omitidas, resultado do lint.

## Onde procurar, por stack

| Stack | Ficheiros | O que dá |
|-------|-----------|----------|
| CSS puro | `:root { --x: … }` em `*.css` | cores, espaço, tipografia nomeados |
| Tailwind | `tailwind.config.{js,ts}` → `theme` / `theme.extend`; v4: `@theme` no CSS | paleta, fontes, raios, breakpoints |
| SCSS / Less | `_variables.scss`, `$nome:` | os mesmos, por variável |
| MUI | `createTheme({ palette, typography, shape, spacing })` | paleta, tipografia, raio base |
| Chakra | `extendTheme({ colors, fonts, radii, space })` | idem |
| Sem tokens | declarações repetidas em `*.css`, `style=` | contar ocorrências; só entra o que se repete |
| Página ao vivo | `<link rel=stylesheet>` e `<style>` do `html` | custom properties e regras efectivas |
