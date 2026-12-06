// Sonda de foco por teclado (um passo por avaliação). Efeito lateral único: o foco que o Tab move.
//
// PROTOCOLO (o teste scripts/tests/a11y-probes.test.mjs é a especificação):
//  0. Activar a emulação de foco (sem ela, numa janela headed sem foco, :focus/:focus-visible
//     podem não aplicar e visibleFocus sai false em tudo):
//       CDP Emulation.setFocusEmulationEnabled {"enabled":true}
//  1. Pôr o foco no início do documento (a tab pode já ter sido usada), limpar estado antigo e
//     definir o limite de passos (por omissão 40; máx. 50), numa só avaliação:
//       (() => { const b = document.body, t = b.getAttribute('tabindex'); b.setAttribute('tabindex', '-1'); b.focus();
//         if (t === null) b.removeAttribute('tabindex'); else b.setAttribute('tabindex', t);
//         delete globalThis.__prumoFocusLog; delete globalThis.__prumoFocusEls; globalThis.__prumoTabSteps = 40;
//         return document.activeElement === b; })()
//  2. Repetir até a resposta trazer `done: true`:
//       a) CDP Input.dispatchKeyEvent {"type":"keyDown","key":"Tab","code":"Tab","windowsVirtualKeyCode":9}
//       b) CDP Input.dispatchKeyEvent {"type":"keyUp", "key":"Tab","code":"Tab","windowsVirtualKeyCode":9}
//       c) avaliar este ficheiro (regista o elemento focado como mais um passo)
//     Cada avaliação acumula em globalThis.__prumoFocusLog e devolve o log até ao momento.
//  3. A corrida termina (done: true) quando: o foco volta ao <body> / sai da página (nota "foco saiu
//     da página"), um elemento repete (nota "ciclo em <selector>", o repetido não conta como passo;
//     se o repetido for um iframe ou tiver shadowRoot, o foco está a andar lá dentro: nota "foco dentro
//     de <selector> (iframe/shadow DOM): ordem interna não verificada", sem alegar armadilha)
//     ou se chega ao limite (nota "limite de N passos"). Ao terminar, a sonda foca o <body> (tabindex=-1 temporário,
//     para que o Tab seguinte recomece no início do documento), apaga o estado (__prumoFocusLog/__prumoFocusEls/__prumoTabSteps) e a corrida
//     seguinte recomeça do zero. Antes do fim, `done: false` e `items` parciais. O tabindex que o
//     <body> tivesse antes é reposto.
//  4. No fim (ou se a corrida parar a meio): CDP Emulation.setFocusEmulationEnabled {"enabled":false}
//  visibleFocus é heurístico: outline visível, box-shadow ou :focus-visible com sombra/contorno.
(() => {
  const sel = (el) => {
    if (el.id) return `${el.tagName.toLowerCase()}#${CSS.escape(el.id)}`;
    const partes = [];
    for (let n = el; n && n.nodeType === 1 && n !== document.documentElement; n = n.parentElement) {
      const irmaos = n.parentElement ? [...n.parentElement.children].filter((c) => c.tagName === n.tagName) : [n];
      partes.unshift(n.tagName.toLowerCase() + (irmaos.length > 1 ? `:nth-of-type(${irmaos.indexOf(n) + 1})` : ''));
    }
    return partes.join(' > ');
  };
  const g = globalThis;
  const limite = Math.min(50, Math.max(1, parseInt(g.__prumoTabSteps, 10) || 40));
  const log = g.__prumoFocusLog || (g.__prumoFocusLog = []);
  const els = g.__prumoFocusEls || (g.__prumoFocusEls = []);
  const notes = [];
  let done = false;
  const el = document.activeElement;
  if (!el || el === document.body || el === document.documentElement) {
    notes.push('foco saiu da página');
    done = true;
  } else if (els.includes(el)) {
    if (el.tagName === 'IFRAME' || el.shadowRoot) {
      notes.push(`foco dentro de ${sel(el)} (iframe/shadow DOM): ordem interna não verificada`);
    } else {
      notes.push(`ciclo em ${sel(el)}`);
    }
    done = true;
  } else {
    const cs = getComputedStyle(el);
    const anel = cs.outlineStyle !== 'none' && parseFloat(cs.outlineWidth) > 0;
    const sombra = cs.boxShadow !== 'none';
    els.push(el);
    log.push({ step: log.length + 1, selector: sel(el), visibleFocus: anel || sombra });
    if (log.length >= limite) { notes.push(`limite de ${limite} passos`); done = true; }
  }
  const items = log.slice();
  if (done) {
    // blur() não repõe o ponto de partida da navegação por teclado: focar o body (tabindex temporário) repõe.
    const b = document.body;
    const anterior = b.getAttribute('tabindex');
    b.setAttribute('tabindex', '-1');
    b.focus();
    if (anterior === null) b.removeAttribute('tabindex');
    else b.setAttribute('tabindex', anterior);
    delete g.__prumoFocusLog; delete g.__prumoFocusEls; delete g.__prumoTabSteps;
  }
  return { probe: 'focus-order', items, truncated: false, done, ...(notes.length ? { notes } : {}) };
})()
