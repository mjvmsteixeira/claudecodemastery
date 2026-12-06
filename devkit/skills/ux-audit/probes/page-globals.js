// Sonda read-only: verificações globais da página (lang, title, zoom no viewport, h1).
// viewport-zoom é falso com user-scalable=no/0 ou maximum-scale < 2 (impede ampliar, WCAG 1.4.4).
(() => {
  const lang = (document.documentElement.getAttribute('lang') || '').trim();
  const title = (document.title || '').trim();
  const vp = document.querySelector('meta[name=viewport]');
  const conteudo = vp ? (vp.getAttribute('content') || '') : '';
  const props = {};
  for (const par of conteudo.split(/[,;]/)) {
    const [k, v] = par.split('=').map((x) => (x || '').trim().toLowerCase());
    if (k) props[k] = v;
  }
  const max = parseFloat(props['maximum-scale']);
  const bloqueia = ['no', '0'].includes(props['user-scalable']) || (!Number.isNaN(max) && max < 2);
  const h1 = document.querySelectorAll('h1').length;
  return {
    probe: 'page-globals',
    items: [
      { check: 'lang', ok: lang !== '', value: lang },
      { check: 'title', ok: title !== '', value: title },
      { check: 'viewport-zoom', ok: !bloqueia, value: conteudo },
      { check: 'h1', ok: h1 > 0, value: h1 },
    ],
    truncated: false,
  };
})()
