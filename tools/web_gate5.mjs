// Muse S4 gate, pass 2: corrected depart-button coordinate + longer
// waits for the IndexedDB filesystem sync.
import { writeFileSync } from 'node:fs';

const OUT = '/home/hatch/workspace/mountaineering-game/reports/muse-verify3-web/';
const URL = 'http://127.0.0.1:8931/index.html';
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

const targets = await (await fetch('http://127.0.0.1:9333/json/list')).json();
const page = targets.find((t) => t.type === 'page');
const ws = new WebSocket(page.webSocketDebuggerUrl);
await new Promise((res, rej) => { ws.onopen = res; ws.onerror = rej; });
let seq = 0;
const pending = new Map();
ws.onmessage = (ev) => {
  const msg = JSON.parse(ev.data);
  if (msg.id && pending.has(msg.id)) { pending.get(msg.id)(msg); pending.delete(msg.id); }
};
function cmd(method, params = {}) {
  const id = ++seq;
  return new Promise((res) => { pending.set(id, res); ws.send(JSON.stringify({ id, method, params })); });
}
async function evaluate(expression) {
  const r = await cmd('Runtime.evaluate', { expression, awaitPromise: true, returnByValue: true });
  if (r.result?.exceptionDetails) return { error: JSON.stringify(r.result.exceptionDetails).slice(0, 300) };
  return r.result?.result?.value;
}
async function shot(name) {
  const r = await cmd('Page.captureScreenshot', { format: 'png' });
  writeFileSync(OUT + name, Buffer.from(r.result.data, 'base64'));
  console.log('SHOT', name);
}
async function click(fx, fy) {
  const x = Math.round(1440 * fx), y = Math.round(810 * fy);
  await cmd('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y });
  await sleep(150);
  await cmd('Input.dispatchMouseEvent', { type: 'mousePressed', x, y, button: 'left', clickCount: 1 });
  await sleep(80);
  await cmd('Input.dispatchMouseEvent', { type: 'mouseReleased', x, y, button: 'left', clickCount: 1 });
  console.log('CLICK', x, y);
}
async function waitBoot(tag) {
  for (let i = 0; i < 30; i++) {
    await sleep(2500);
    const state = await evaluate(`(() => {
      const c = document.querySelector('canvas');
      const s = document.getElementById('status');
      return { canvas: !!c, sd: s ? getComputedStyle(s).display : 'none' };
    })()`);
    if (state && state.canvas && state.sd === 'none') { console.log('BOOTED', tag); return true; }
  }
  console.log('BOOT TIMEOUT', tag);
  return false;
}
const dumpIdb = () => evaluate(`(async () => {
  const out = [];
  for (const info of await indexedDB.databases()) {
    const db = await new Promise((res, rej) => {
      const r = indexedDB.open(info.name);
      r.onsuccess = () => res(r.result); r.onerror = () => rej(r.error);
    });
    const stores = {};
    for (const sn of Array.from(db.objectStoreNames)) {
      stores[sn] = await new Promise((res, rej) => {
        const req = db.transaction(sn, 'readonly').objectStore(sn).getAllKeys();
        req.onsuccess = () => res(req.result.map(String).slice(0, 30)); req.onerror = () => rej(req.error);
      });
    }
    db.close();
    out.push({ name: info.name, stores });
  }
  return out;
})()`);

await cmd('Page.enable');
await cmd('Runtime.enable');
await cmd('Emulation.setDeviceMetricsOverride', { width: 1440, height: 810, deviceScaleFactor: 1, mobile: false });
await cmd('Page.navigate', { url: URL });
await waitBoot('first');
await sleep(6000);
await shot('web5-01-title.png');
await click(0.776, 0.601); // 新しく始める
await sleep(3000);
await shot('web5-02-after-newgame.png');
await click(0.753, 0.384); // この山を登る
await sleep(3000);
await shot('web5-03-preparation.png');
await click(0.788, 0.935); // 出発する (button centre)
await sleep(4000);
await shot('web5-04-expedition.png');
console.log('IDB after depart (t+4s)', JSON.stringify(await dumpIdb()));
await sleep(8000);
console.log('IDB after depart (t+12s)', JSON.stringify(await dumpIdb()));
await shot('web5-05-expedition-later.png');

await cmd('Page.reload');
await waitBoot('after reload');
await sleep(5000);
await shot('web5-06-title-after-reload.png');
await click(0.776, 0.558); // 続きから始める
await sleep(4000);
await shot('web5-07-continued.png');
ws.close();
console.log('DONE');
