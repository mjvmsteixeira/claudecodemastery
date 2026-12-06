// Sonda read-only: áreas de toque dos elementos interactivos visíveis.
// WCAG 2.2: < 24x24 px CSS = "fail" (2.5.8 AA); < 44x44 = "warn" (2.5.5 AAA).
// Ordem: todos os "fail", depois todos os "warn" (ordem do documento em cada grupo); máx. 50 items.
// Ligações inline no meio de texto ficam de fora (excepção do 2.5.8).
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
  const candidatos = document.querySelectorAll(
    'a[href], button, input:not([type=hidden]), select, textarea, [role=button], [tabindex]:not([tabindex="-1"])'
  );
  const fail = [];
  const warn = [];
  for (const el of candidatos) {
    const cs = getComputedStyle(el);
    if (cs.visibility === 'hidden' || cs.display === 'none') continue;
    if (el.tagName === 'A' && cs.display === 'inline') continue;
    const r = el.getBoundingClientRect();
    if (r.width === 0 || r.height === 0) continue;
    const w = Math.round(r.width * 10) / 10;
    const h = Math.round(r.height * 10) / 10;
    if (w < 24 || h < 24) fail.push({ selector: sel(el), width: w, height: h, level: 'fail' });
    else if (w < 44 || h < 44) warn.push({ selector: sel(el), width: w, height: h, level: 'warn' });
  }
  const todos = fail.concat(warn);
  return { probe: 'tap-targets', items: todos.slice(0, MAX), truncated: todos.length > MAX };
})()
