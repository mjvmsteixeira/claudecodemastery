# Verificação activa de acessibilidade (passo 3c)

Cinco sondas em `probes/*.js` (cada uma um IIFE que devolve `{ probe, items, truncated, notes? }`).
Só lêem o DOM; o único efeito lateral é o foco que o Tab move. Máximo de 50 items por sonda
(`truncated: true` se houver mais).

## 1. Consentimento

Antes de qualquer `eval`/`evalraw`, mostrar ao utilizador: as sondas (nomes), o target/URL da tab
e que o Tab move o foco. Pedir "sim". Sem "sim", ou se o guard bloquear, o relatório diz
"verificação activa não corrida: <razão>" e o audit segue sem 3c.

- Modo `prod`: o guard exige `PRUMO_CHROME_LIVE_ACTIVE=1`. Dizer ao utilizador para o exportar
  na sua shell; nunca o exportar por ele.
- Contexto de audit: bloqueado sem `PRUMO_AUDIT_APPLY=1`. Reportar a razão que o guard der e continuar.

## 2. Comandos

`GUARD` resolve-se como no passo 3b; `P` (directório das sondas) como no passo 3c do SKILL.md.
`<t>` é o targetId de `bash "$GUARD" list`.

```bash
for s in tap-targets orphan-inputs page-globals contrast; do
  bash "$GUARD" eval <t> "$(cat "$P/$s.js")"
done
```

### Protocolo do Tab (`focus-order`)

Um passo por avaliação. Com o foco no `<body>` (página recém-carregada):

1. Opcional, limite de passos (por omissão 40; máx. 50):
   `bash "$GUARD" eval <t> "globalThis.__prumoTabSteps = 40"`
2. Repetir até a resposta trazer `done: true`:
   - a) `bash "$GUARD" evalraw <t> Input.dispatchKeyEvent '{"type":"keyDown","key":"Tab","code":"Tab","windowsVirtualKeyCode":9}'`
   - b) `bash "$GUARD" evalraw <t> Input.dispatchKeyEvent '{"type":"keyUp","key":"Tab","code":"Tab","windowsVirtualKeyCode":9}'`
   - c) `bash "$GUARD" eval <t> "$(cat "$P/focus-order.js")"` (regista o elemento focado como mais um passo)
3. Cada avaliação acumula em `globalThis.__prumoFocusLog` e devolve o log até ao momento. A corrida
   termina (`done: true`) quando: o foco volta ao `<body>` / sai da página (nota "foco saiu da
   página"); um elemento repete (nota "ciclo em <selector>", o repetido não conta como passo; se
   o repetido for um iframe ou tiver shadowRoot, nota "foco dentro de <selector> (iframe/shadow
   DOM): ordem interna não verificada", sem alegar armadilha); ou se chega ao limite (nota "limite
   de N passos"). Ao terminar, a sonda foca o `<body>` (tabindex=-1 temporário, para que o Tab
   seguinte recomece no início do documento), apaga o estado
   (`__prumoFocusLog`/`__prumoFocusEls`/`__prumoTabSteps`) e a corrida seguinte recomeça do zero.
   Antes do fim, `done: false` e `items` parciais.

`visibleFocus` é heurístico (outline visível, box-shadow ou `:focus-visible` com sombra/contorno).

## 3. Leitura dos resultados

| Sonda | Item | Finding |
|---|---|---|
| `tap-targets` | `{selector,width,height,level}` | `fail` (< 24x24 px, WCAG 2.2 2.5.8 AA) → alta; `warn` (< 44x44, 2.5.5 AAA) → média |
| `orphan-inputs` | `{selector,tag,type,name}` | campo sem nome acessível (1.3.1 / 4.1.2) → alta |
| `page-globals` | `{check,ok,value}` com `lang`, `title`, `viewport-zoom`, `h1` | `ok:false` → `lang`/`title`/`viewport-zoom` média; `h1` ausente baixa |
| `contrast` | `{selector,ratio,required,level}` | `fail` (4.5:1 normal, 3:1 grande) → alta; `ok` não gera finding; `indeterminado` → info |
| `focus-order` | `{step,selector,visibleFocus}` + `notes` | `visibleFocus:false` → média (2.4.7); "ciclo em" antes de percorrer a página → alta (2.1.2, armadilha); ordem dos passos ilógica face ao layout → média (2.4.3) |

Mapeamento geral: `fail` → alta; `warn` → média; `indeterminado` → info + `shot`.

## 4. Limites

- **Contraste sobre gradiente/imagem, cor semitransparente ou formato desconhecido:** a sonda não
  inventa ratio, devolve `indeterminado` com `reason`. Conferir com `bash "$GUARD" shot <t>` e
  marcar o finding como info.
- **`truncated: true`:** reportar "50 de N+" e agrupar por padrão; não pedir mais.
- **Armadilha de foco:** a sonda pára ao fim de N passos ou ao repetir um elemento; reportar o ciclo e o selector.
- **Iframe cross-origin:** `eval` não entra. Dizer no relatório que o conteúdo do iframe não foi verificado.
- Todos os findings desta verificação levam a origem "verificação activa (chrome-live, <URL>)".
