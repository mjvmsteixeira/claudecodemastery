# Verificação activa de acessibilidade (passo 3c)

Cinco sondas em `probes/*.js` (cada uma um IIFE que devolve `{ probe, items, truncated, notes? }`).
Só lêem o DOM; o único efeito lateral é o foco que o Tab move (mais a emulação de foco, desligada
no fim). Máximo de 50 items por sonda (`truncated: true` se houver mais).

## 1. Consentimento

Antes de qualquer `eval`/`evalraw`, mostrar ao utilizador: as sondas (nomes), o target/URL da tab
e que o Tab move o foco. Pedir "sim". Sem "sim", ou se o guard bloquear, o relatório diz
"verificação activa não corrida: <razão>" e o audit segue sem 3c.

- Modo `prod`: o guard exige `PRUMO_CHROME_LIVE_ACTIVE=1`. Dizer ao utilizador para o exportar
  na sua shell; nunca o exportar por ele.
- Contexto de audit: bloqueado sem `PRUMO_AUDIT_APPLY=1`. Reportar a razão que o guard der e continuar.

## 2. Comandos

`GUARD` resolve-se como no passo 3b; `P` (directório das sondas) como no passo 3c do SKILL.md.
`<t>` é o targetId de `bash "$GUARD" list`. Em cada bloco, `g` corre o guard e só mostra o stderr
se a chamada falhar (o modo `dev` escreve um aviso por cada verbo activo); qualquer bloqueio ou erro
(exit ≠ 0) pára o ciclo com a razão do guard. Cada bloco é autónomo (uma chamada Bash cada).

```bash
T=<t>
ERR="$(mktemp)"
g() { bash "$GUARD" "$@" 2>"$ERR" || { cat "$ERR" >&2; return 1; }; }
for s in tap-targets orphan-inputs page-globals contrast; do
  g eval "$T" "$(cat "$P/$s.js")" || { echo "PARADO em $s: o guard bloqueou ou falhou (razão acima)"; break; }
done
rm -f "$ERR"
```

### Protocolo do Tab (`focus-order`)

Um passo por avaliação, num só bloco (`N` é o limite de passos, por omissão 40, máx. 50). O arranque activa a emulação de foco (sem ela, numa janela sem
foco, `:focus`/`:focus-visible` podem não aplicar e `visibleFocus` sai `false` em tudo) e põe o foco
no início do documento (tabindex temporário no `<body>`, repondo o que lá estivesse), por isso
serve também numa tab que o utilizador já usou. Só a resposta final (`"done": true`) é impressa.

```bash
T=<t>; N=40
ERR="$(mktemp)"
g() { bash "$GUARD" "$@" 2>"$ERR" || { cat "$ERR" >&2; return 1; }; }
INI="(() => { const b = document.body, t = b.getAttribute('tabindex'); b.setAttribute('tabindex', '-1'); b.focus(); if (t === null) b.removeAttribute('tabindex'); else b.setAttribute('tabindex', t); delete globalThis.__prumoFocusLog; delete globalThis.__prumoFocusEls; globalThis.__prumoTabSteps = $N; return document.activeElement === b; })()"
FIM=""
if g evalraw "$T" Emulation.setFocusEmulationEnabled '{"enabled":true}' >/dev/null && g eval "$T" "$INI" >/dev/null; then
  for i in $(seq 1 $((N + 5))); do
    g evalraw "$T" Input.dispatchKeyEvent '{"type":"keyDown","key":"Tab","code":"Tab","windowsVirtualKeyCode":9}' >/dev/null \
      && g evalraw "$T" Input.dispatchKeyEvent '{"type":"keyUp","key":"Tab","code":"Tab","windowsVirtualKeyCode":9}' >/dev/null \
      && R="$(g eval "$T" "$(cat "$P/focus-order.js")")" \
      || { echo "focus-order PARADO no passo $i: o guard bloqueou ou falhou (razão acima)"; FIM=1; break; }
    if printf '%s' "$R" | grep -q '"done": true'; then printf '%s\n' "$R"; FIM=1; break; fi
  done
  [ -n "$FIM" ] || echo "focus-order sem done:true ao fim de $((N + 5)) passos"
else
  echo "focus-order NÃO CORRIDO: o guard bloqueou ou falhou no arranque (razão acima)"
fi
g evalraw "$T" Emulation.setFocusEmulationEnabled '{"enabled":false}' >/dev/null
rm -f "$ERR"
```

Cada avaliação acumula em `globalThis.__prumoFocusLog` e devolve o log até ao momento (`done: false`
e `items` parciais). A corrida termina (`done: true`) quando: o foco volta ao `<body>` / sai da
página (nota "foco saiu da página"); um elemento repete (nota "ciclo em <selector>", o repetido não
conta como passo; se o repetido for um iframe ou tiver shadowRoot, nota "foco dentro de <selector>
(iframe/shadow DOM): ordem interna não verificada", sem alegar armadilha); ou se chega ao limite
(nota "limite de N passos"). Ao terminar, a sonda foca o `<body>` (tabindex=-1 temporário, repondo
o tabindex que o `<body>` tivesse) e apaga o estado (`__prumoFocusLog`/`__prumoFocusEls`/`__prumoTabSteps`).
Se o ciclo parar a meio, o relatório diz "verificação de foco incompleta: <razão>".

`visibleFocus` é heurístico (outline visível, box-shadow ou `:focus-visible` com sombra/contorno).

## 3. Leitura dos resultados

| Sonda | Item | Finding |
|---|---|---|
| `tap-targets` | `{selector,type,width,height,level}` | `fail` (< 24x24 px, WCAG 2.2 2.5.8 AA) → alta só depois de afastar as excepções do 2.5.8 (espaçamento de 24 px até aos alvos vizinhos, controlo nativo do user agent sem estilo, como checkbox/radio, input alargado por `<label>`, controlo equivalente noutro sítio da página); se não der para as afastar → média com a nota "confirmar excepção 2.5.8". `warn` (< 44x44, 2.5.5 AAA) → média |
| `orphan-inputs` | `{selector,tag,type,name}` | campo sem nome acessível (1.3.1 / 4.1.2) → alta |
| `page-globals` | `{check,ok,value}` com `lang`, `title`, `viewport-zoom`, `h1` | `ok:false` → `lang`/`title`/`viewport-zoom` média; `h1` ausente baixa |
| `contrast` | `{selector,ratio,required,level}` | `fail` (4.5:1 normal, 3:1 grande) → alta; `ok` não gera finding; `indeterminado` → info |
| `focus-order` | `{step,selector,visibleFocus}` + `notes` | `visibleFocus:false` → média (2.4.7); "ciclo em" antes de percorrer a página → alta (2.1.2, armadilha) só depois de confirmar que não há um diálogo/modal aberto (aí o ciclo é o comportamento correcto) ou, havendo, que o Escape não o fecha; sem essa confirmação → média com a nota "confirmar armadilha"; ordem dos passos ilógica face ao layout → média (2.4.3) |

Mapeamento geral (salvo as ressalvas da tabela): `fail` → alta; `warn` → média; `indeterminado` → info + `shot`.

## 4. Limites

- **Contraste sobre gradiente/imagem, cor semitransparente ou formato desconhecido:** a sonda não
  inventa ratio, devolve `indeterminado` com `reason`. Conferir com `bash "$GUARD" shot <t>` e
  marcar o finding como info.
- **`truncated: true`:** reportar "50 de N+" e agrupar por padrão; não pedir mais.
- **Armadilha de foco:** a sonda pára ao fim de N passos ou ao repetir um elemento; reportar o ciclo e o selector.
- **Iframe cross-origin:** `eval` não entra. Dizer no relatório que o conteúdo do iframe não foi verificado.
- Todos os findings desta verificação levam a origem "verificação activa (chrome-live, <URL>)".
