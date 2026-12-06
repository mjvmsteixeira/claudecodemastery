// Sonda read-only: áreas de toque dos elementos interactivos visíveis.
// WCAG 2.2: < 24x24 px CSS = "fail" (2.5.8 AA); < 44x44 = "warn" (2.5.5 AAA).
// Ordem: todos os "fail", depois todos os "warn" (ordem do documento em cada grupo); máx. 50 items.
// Ligações inline no meio de texto ficam de fora (excepção do 2.5.8). As outras excepções do 2.5.8
// (espaçamento, controlo nativo do user agent, input alargado por <label>, controlo equivalente)
// ficam para o agente confirmar: `type` (tipo do input, ou a tag) ajuda a reconhecê-las.
// A comparação usa as medidas reais; o arredondamento a 0,1 px é só para mostrar.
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
    const item = () => ({
      selector: sel(el),
      type: el.tagName === 'INPUT' ? el.type : el.tagName.toLowerCase(),
      width: Math.round(r.width * 10) / 10,
      height: Math.round(r.height * 10) / 10,
    });
    if (r.width < 24 || r.height < 24) fail.push({ ...item(), level: 'fail' });
    else if (r.width < 44 || r.height < 44) warn.push({ ...item(), level: 'warn' });
  }
  const todos = fail.concat(warn);
  return { probe: 'tap-targets', items: todos.slice(0, MAX), truncated: todos.length > MAX };
})()
