// Sonda read-only: campos de formulário sem nome acessível.
// Conta como etiquetado: <label> associado, aria-label, aria-labelledby ou title não vazios.
// O placeholder sozinho não conta. Máx. 50 items.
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
  const campos = document.querySelectorAll(
    'input:not([type=hidden]):not([type=submit]):not([type=button]):not([type=reset]):not([type=image]), select, textarea'
  );
  const orfaos = [];
  for (const el of campos) {
    const tem = (a) => (el.getAttribute(a) || '').trim() !== '';
    if (tem('aria-label') || tem('aria-labelledby') || tem('title')) continue;
    if (el.labels && el.labels.length > 0) continue;
    orfaos.push({
      selector: sel(el),
      tag: el.tagName.toLowerCase(),
      type: el.tagName === 'INPUT' ? el.type : null,
      name: el.getAttribute('name') || null,
    });
  }
  return { probe: 'orphan-inputs', items: orfaos.slice(0, MAX), truncated: orfaos.length > MAX };
})()
