// Sonda read-only: contraste de texto (algoritmo de luminância relativa WCAG 2.x).
// Limiar: 4.5:1 texto normal; 3:1 texto grande (>= 24 px, ou >= 18.66 px e bold).
// O fundo sobe pelos antepassados até uma cor opaca (sem cor = branco do canvas).
// Fundo com background-image (gradiente/imagem), cor semitransparente ou formato de cor
// desconhecido → "indeterminado" com razão, sem inventar ratio (conferir com `shot`).
// Ordem dos items: fail, indeterminado, ok; máx. 50.
(() => {
  const MAX = 50;
  const sel = (el) => {
    if (el.id) return `${el.tagName.toLowerCase()}#${CSS.escape(el.id)}`;
    const partes = [];
    for (let n = el; n && n.nodeType === 1 && n !== document.documentElement; n = n.parentElement) {
      const irmaos = n.parentElement ? [...n.parentElement.children].filter((c) => c.tagName === n.tagName) : [n];
      partes.unshift(n.tagName.toLowerCase() + (irmaos.length > 1 ? `:nth-of-type(${irmaos.indexOf(n) + 1})` : ''));
    }
    return partes.join(' > ');
  };
  const cor = (s) => {
    const m = /^rgba?\(\s*([\d.]+)[,\s]+([\d.]+)[,\s]+([\d.]+)(?:[,\s/]+([\d.]+%?))?\s*\)$/.exec(s);
    if (!m) return null;
    let a = m[4] === undefined ? 1 : parseFloat(m[4]) / (m[4].endsWith('%') ? 100 : 1);
    return { r: +m[1], g: +m[2], b: +m[3], a };
  };
  const lum = ({ r, g, b }) => {
    const f = (v) => { v /= 255; return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4); };
    return 0.2126 * f(r) + 0.7152 * f(g) + 0.0722 * f(b);
  };
  const analisa = (el) => {
    const cs = getComputedStyle(el);
    const fg = cor(cs.color);
    if (!fg) return { ratio: null, reason: 'formato de cor não suportado' };
    if (fg.a < 1) return { ratio: null, reason: 'cor do texto semitransparente' };
    let bg = null;
    for (let n = el; n && n.nodeType === 1; n = n.parentElement) {
      const s = getComputedStyle(n);
      if (s.backgroundImage !== 'none') return { ratio: null, reason: 'fundo com gradiente ou imagem' };
      const c = cor(s.backgroundColor);
      if (!c) return { ratio: null, reason: 'formato de cor de fundo não suportado' };
      if (c.a === 0) continue;
      if (c.a < 1) return { ratio: null, reason: 'fundo semitransparente' };
      bg = c; break;
    }
    if (!bg) bg = { r: 255, g: 255, b: 255, a: 1 };
    const [a, b] = [lum(fg), lum(bg)];
    const ratio = (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05);
    return { ratio: Math.round(ratio * 100) / 100 };
  };
  const ordem = { fail: 0, indeterminado: 1, ok: 2 };
  const items = [];
  const walker = document.createTreeWalker(document.body || document.documentElement, NodeFilter.SHOW_ELEMENT);
  for (let el = walker.nextNode(); el; el = walker.nextNode()) {
    if (['SCRIPT', 'STYLE', 'NOSCRIPT', 'TEMPLATE'].includes(el.tagName)) continue;
    const proprio = [...el.childNodes].some((n) => n.nodeType === 3 && n.textContent.trim() !== '');
    if (!proprio) continue;
    const cs = getComputedStyle(el);
    if (cs.visibility === 'hidden' || cs.display === 'none') continue;
    const r = el.getBoundingClientRect();
    if (r.width === 0 || r.height === 0) continue;
    const px = parseFloat(cs.fontSize);
    const negrito = parseInt(cs.fontWeight, 10) >= 700;
    const required = px >= 24 || (px >= 18.66 && negrito) ? 3 : 4.5;
    const a = analisa(el);
    if (a.ratio === null) items.push({ selector: sel(el), ratio: null, required, level: 'indeterminado', reason: a.reason });
    else items.push({ selector: sel(el), ratio: a.ratio, required, level: a.ratio >= required ? 'ok' : 'fail' });
  }
  items.sort((x, y) => ordem[x.level] - ordem[y.level]);
  return { probe: 'contrast', items: items.slice(0, MAX), truncated: items.length > MAX };
})()
