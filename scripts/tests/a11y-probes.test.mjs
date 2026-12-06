#!/usr/bin/env node
// Teste das sondas a11y activas (devkit/skills/ux-audit/probes/*.js) num Chrome headless via CDP.
// Sem Chrome (CHROME_BIN ou caminhos standard) → "SKIP: sem Chrome" e exit 0. Sem dependências npm.
import { spawn } from 'node:child_process';
import { existsSync, mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const AQUI = dirname(fileURLToPath(import.meta.url));
const RAIZ = resolve(AQUI, '..', '..');
const SONDAS = join(RAIZ, 'devkit', 'skills', 'ux-audit', 'probes');
const FIX = join(AQUI, 'fixtures', 'a11y');

const CANDIDATOS = [
  process.env.CHROME_BIN,
  '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
  '/Applications/Chromium.app/Contents/MacOS/Chromium',
  '/usr/bin/google-chrome', '/usr/bin/google-chrome-stable', '/usr/bin/chromium', '/usr/bin/chromium-browser',
].filter(Boolean);
const chromeBin = CANDIDATOS.find((p) => existsSync(p));
if (!chromeBin) { console.log('SKIP: sem Chrome'); process.exit(0); }

const perfil = mkdtempSync(join(tmpdir(), 'a11y-probes-'));
const chrome = spawn(chromeBin, [
  '--headless=new', '--remote-debugging-port=0', `--user-data-dir=${perfil}`,
  '--no-first-run', '--no-default-browser-check', '--disable-gpu', 'about:blank',
], { stdio: 'ignore' });

function limpar() {
  try { chrome.kill('SIGKILL'); } catch {}
  try { rmSync(perfil, { recursive: true, force: true }); } catch {}
}
process.on('exit', limpar);

let total = 0, passou = 0;
function verifica(nome, cond, extra) {
  total++;
  if (cond) { passou++; console.log(`ok   - ${nome}`); }
  else console.log(`FAIL - ${nome}${extra !== undefined ? ' :: ' + JSON.stringify(extra) : ''}`);
}

async function esperaPorta() {
  const f = join(perfil, 'DevToolsActivePort');
  for (let i = 0; i < 100; i++) {
    if (existsSync(f)) {
      const [porta, caminho] = readFileSync(f, 'utf8').split('\n');
      if (porta && caminho) return `ws://127.0.0.1:${porta}${caminho}`;
    }
    await new Promise((r) => setTimeout(r, 100));
  }
  throw new Error('Chrome não expôs a porta de debug');
}

class Cdp {
  constructor(url) {
    this.n = 0; this.pend = new Map();
    this.ws = new WebSocket(url);
    this.pronto = new Promise((ok, ko) => { this.ws.onopen = ok; this.ws.onerror = ko; });
    this.ws.onmessage = (ev) => {
      const m = JSON.parse(ev.data);
      const p = m.id && this.pend.get(m.id);
      if (p) { this.pend.delete(m.id); m.error ? p.ko(new Error(JSON.stringify(m.error))) : p.ok(m.result); }
    };
  }
  send(method, params = {}, sessionId) {
    const id = ++this.n;
    return new Promise((ok, ko) => {
      this.pend.set(id, { ok, ko });
      this.ws.send(JSON.stringify({ id, method, params, ...(sessionId ? { sessionId } : {}) }));
    });
  }
}

let cdp;
async function abre(ficheiro) {
  const url = pathToFileURL(join(FIX, ficheiro)).href;
  const { targetId } = await cdp.send('Target.createTarget', { url });
  const { sessionId } = await cdp.send('Target.attachToTarget', { targetId, flatten: true });
  for (let i = 0; i < 100; i++) {
    const r = await avalia(sessionId, 'location.href + "|" + document.readyState');
    if (r === `${url}|complete`) return sessionId;
    await new Promise((r2) => setTimeout(r2, 50));
  }
  throw new Error(`página não carregou: ${ficheiro}`);
}
async function avalia(sessionId, expression) {
  const r = await cdp.send('Runtime.evaluate', { expression, returnByValue: true }, sessionId);
  if (r.exceptionDetails) throw new Error(JSON.stringify(r.exceptionDetails));
  return r.result.value;
}
const sonda = (nome) => readFileSync(join(SONDAS, `${nome}.js`), 'utf8');
const corre = (s, nome) => avalia(s, sonda(nome));

// Protocolo do Tab: ver o cabeçalho de focus-order.js (e a11y-activo.md, que usa a mesma expressão de arranque).
const inicio = (passos) => "(() => { const b = document.body, t = b.getAttribute('tabindex'); b.setAttribute('tabindex', '-1'); b.focus(); "
  + "if (t === null) b.removeAttribute('tabindex'); else b.setAttribute('tabindex', t); "
  + `delete globalThis.__prumoFocusLog; delete globalThis.__prumoFocusEls; globalThis.__prumoTabSteps = ${passos}; `
  + 'return document.activeElement === b; })()';
async function percorreTab(s, passos) {
  await cdp.send('Emulation.setFocusEmulationEnabled', { enabled: true }, s);
  try {
    if ((await avalia(s, inicio(passos))) !== true) throw new Error('arranque: foco não ficou no body');
    let r;
    for (let i = 0; i < passos + 5; i++) {
      for (const type of ['keyDown', 'keyUp']) {
        await cdp.send('Input.dispatchKeyEvent', { type, key: 'Tab', code: 'Tab', windowsVirtualKeyCode: 9 }, s);
      }
      r = await corre(s, 'focus-order');
      if (r.done) return r;
    }
    throw new Error('focus-order nunca devolveu done:true');
  } finally {
    await cdp.send('Emulation.setFocusEmulationEnabled', { enabled: false }, s);
  }
}

async function main() {
  cdp = new Cdp(await esperaPorta());
  await cdp.pronto;

  // --- violacoes.html ---
  let s = await abre('violacoes.html');

  const tap = await corre(s, 'tap-targets');
  verifica('tap-targets: probe', tap.probe === 'tap-targets');
  verifica('tap-targets: truncated', tap.truncated === true);
  verifica('tap-targets: 50 items', tap.items.length === 50, tap.items.length);
  verifica('tap-targets: forma dos items',
    tap.items.every((i) => i.selector && typeof i.type === 'string' && typeof i.width === 'number' && typeof i.height === 'number' && ['fail', 'warn'].includes(i.level)));
  verifica('tap-targets: fail antes de warn (ordenação)', !tap.items.some((i, k) => i.level === 'fail' && k > 0 && tap.items[k - 1].level === 'warn'));
  verifica('tap-targets: 16x16 é fail', tap.items.some((i) => i.width === 16 && i.height === 16 && i.level === 'fail'));

  const orf = await corre(s, 'orphan-inputs');
  verifica('orphan-inputs: 1 item', orf.items.length === 1, orf.items);
  verifica('orphan-inputs: é o input sem label',
    orf.items[0]?.tag === 'input' && orf.items[0]?.type === 'text' && orf.items[0]?.name === 'nome', orf.items[0]);

  const pg = await corre(s, 'page-globals');
  const g = (c) => pg.items.find((i) => i.check === c);
  verifica('page-globals: lang falso', g('lang')?.ok === false, g('lang'));
  verifica('page-globals: title falso', g('title')?.ok === false, g('title'));
  verifica('page-globals: viewport-zoom falso', g('viewport-zoom')?.ok === false, g('viewport-zoom'));
  verifica('page-globals: h1 falso', g('h1')?.ok === false, g('h1'));

  const ct = await corre(s, 'contrast');
  const fail = ct.items.filter((i) => i.level === 'fail');
  verifica('contrast: 1 fail com ratio ≈ 1.07', fail.length === 1 && Math.abs(fail[0].ratio - 1.07) <= 0.02, fail);
  verifica('contrast: fail requer 4.5', fail[0]?.required === 4.5);
  const ok = ct.items.filter((i) => i.level === 'ok');
  verifica('contrast: 1 ok', ok.length === 1 && ok[0].ratio > 15, ok);
  const ind = ct.items.filter((i) => i.level === 'indeterminado');
  verifica('contrast: 1 indeterminado sem ratio e com razão',
    ind.length === 1 && ind[0].ratio === null && /gradiente|imagem/.test(ind[0].reason || ''), ind);

  const f3 = await percorreTab(s, 3);
  verifica('focus-order 3 passos: 3 items', f3.items.length === 3, f3.items);
  verifica('focus-order: algum visibleFocus false', f3.items.some((i) => i.visibleFocus === false), f3.items);
  verifica('focus-order: botão com anel por defeito é visibleFocus true', f3.items[1]?.visibleFocus === true, f3.items[1]);
  verifica('focus-order: foco devolvido ao body',
    (await avalia(s, 'document.activeElement === document.body')) === true);
  const f3b = await percorreTab(s, 3);
  verifica('focus-order: segunda corrida recomeça no início do documento',
    f3b.items.length === 3 && f3b.items[0].selector === f3.items[0].selector, [f3.items[0], f3b.items[0]]);
  verifica('focus-order: estado limpo (nova corrida recomeça)',
    (await avalia(s, 'globalThis.__prumoFocusLog === undefined')) === true);
  verifica('focus-order: body sem tabindex depois da corrida',
    (await avalia(s, "document.body.hasAttribute('tabindex')")) === false);

  // Tab já usada: o foco está a meio da página; o arranque devolve-o ao início do documento.
  await avalia(s, '[...document.querySelectorAll("button, a[href], input")].at(-1).focus()');
  const fMeio = await percorreTab(s, 3);
  verifica('focus-order: arranque com foco a meio recomeça no início do documento',
    fMeio.items[0]?.selector === f3.items[0].selector, [f3.items[0], fMeio.items[0]]);

  const f40 = await percorreTab(s, 40);
  verifica('focus-order limite N=40: 40 steps', f40.items.length === 40 && f40.items[39].step === 40, f40.items.length);
  verifica('focus-order limite: nota de limite', (f40.notes || []).some((n) => /limite/.test(n)), f40.notes);
  verifica('focus-order limite: foco no body',
    (await avalia(s, 'document.activeElement === document.body')) === true);

  // --- alvos.html ---
  s = await abre('alvos.html');
  const t2 = await corre(s, 'tap-targets');
  verifica('tap-targets alvos: fail (16x16) antes de warn (30x30), 48x48 ausente, sem truncagem',
    t2.truncated === false && t2.items.length === 2 && t2.items[0].level === 'fail' && t2.items[0].width === 16
      && t2.items[1].level === 'warn' && t2.items[1].width === 30, t2.items);
  verifica('tap-targets alvos: type do item é a tag (button)', t2.items.every((i) => i.type === 'button'), t2.items);
  await avalia(s, "(() => { const b = document.createElement('button'); b.id = 'quase'; "
    + "b.style.cssText = 'width:23.96px;height:30px;padding:0;border:0'; document.body.append(b); })()");
  const t3 = await corre(s, 'tap-targets');
  const quase = t3.items.find((i) => i.selector === 'button#quase');
  verifica('tap-targets: 23.96 px é fail (compara sem arredondar)', quase?.level === 'fail', quase);
  await avalia(s, "document.getElementById('quase').remove()");
  const fc = await percorreTab(s, 40);
  verifica('focus-order alvos: sai da página (nota "foco saiu da página"), 3 steps, foco no body',
    fc.done === true && fc.items.length === 3 && (fc.notes || []).some((n) => /saiu da página/.test(n))
      && (await avalia(s, 'document.activeElement === document.body')) === true, fc);
  await avalia(s, "document.body.setAttribute('tabindex', '0')");
  const fTi = await percorreTab(s, 40);
  verifica('focus-order: tabindex="0" prévio do body é reposto',
    fTi.done === true && (await avalia(s, "document.body.getAttribute('tabindex')")) === '0', fTi);

  // --- armadilha.html: o Tab fica preso entre dois botões ---
  s = await abre('armadilha.html');
  const ar = await percorreTab(s, 40);
  verifica('focus-order armadilha: nota "ciclo em"', (ar.notes || []).some((n) => /^ciclo em /.test(n)), ar.notes);
  verifica('focus-order armadilha: 2 steps e foco no body',
    ar.items.length === 2 && (await avalia(s, 'document.activeElement === document.body')) === true, ar.items);

  // --- iframe.html: o foco anda dentro do iframe, sem falsa armadilha ---
  s = await abre('iframe.html');
  const fr = await percorreTab(s, 40);
  verifica('focus-order iframe: nota de iframe, sem "ciclo em"',
    (fr.notes || []).some((n) => /iframe\/shadow DOM/.test(n)) && !(fr.notes || []).some((n) => /^ciclo em /.test(n)), fr);

  // --- sondas só lêem: o DOM não mudou ---
  s = await abre('violacoes.html');
  const antes = await avalia(s, 'document.documentElement.outerHTML');
  for (const n of ['tap-targets', 'orphan-inputs', 'page-globals', 'contrast']) await corre(s, n);
  verifica('sondas estáticas não alteram o DOM', (await avalia(s, 'document.documentElement.outerHTML')) === antes);
}

try {
  await main();
} catch (e) {
  console.log(`FAIL - excepção: ${e.message}`);
  total++;
}
limpar();
console.log(`${passou === total ? 'PASS' : 'FAIL'} ${passou}/${total}`);
process.exit(passou === total ? 0 : 1);
