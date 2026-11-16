// Muse S4 gate: drive the Web build in real Chromium via CDP.
// Flow: title -> new game -> Fuji -> depart (autosave to IndexedDB)
//       -> inspect IndexedDB -> reload -> continue -> expedition resumed.
import { writeFileSync } from 'node:fs';

const OUT = '/home/hatch/workspace/mountaineering-game/reports/muse-verify/';
const URL = 'http://127.0.0.1:8931/index.html';
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

const targets = await (await fetch('http://127.0.0.1:9333/json/list')).json();
const page = targets.find((t) => t.type === 'page');
if (!page) throw new Error('no page target');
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
  if (r.result?.exceptionDetails) return { error: JSON.stringify(r.result.exceptionDetails).slice(0, 400) };
  return r.result?.result?.value;
}
async function shot(name) {
  const r = await cmd('Page.captureScreenshot', { format: 'png' });
  writeFileSync(OUT + name, Buffer.from(r.result.data, 'base64'));
  console.log('SHOT', name);
}
async function click(fx, fy) {
  const x = Math.round(1440 * fx), y = Math.round(810 * fy);
  await cmd('Input.dispatchMouseEvent', { type: 'mousePressed', x, y, button: 'left', clickCount: 1 });
  await cmd('Input.dispatchMouseEvent', { type: 'mouseReleased', x, y, button: 'left', clickCount: 1 });
  console.log('CLICK', x, y);
}

await cmd('Page.enable');
await cmd('Runtime.enable');
await cmd('Emulation.setDeviceMetricsOverride', { width: 1440, height: 810, deviceScaleFactor: 1, mobile: false });
await cmd('Page.navigate', { url: URL });

// Wait for the engine to boot: poll until the canvas has real size and
// the Godot loading progress is gone (status element hidden / canvas focused).
let booted = false;
for (let i = 0; i < 30; i++) {
  await sleep(3000);
  const state = await evaluate(`(() => {
    const c = document.querySelector('canvas');
    const status = document.getElementById('status');
    return { canvas: !!c, w: c ? c.width : 0, h: c ? c.height : 0,
             statusDisplay: status ? getComputedStyle(status).display : 'none' };
  })()`);
  console.log('BOOT POLL', i, JSON.stringify(state));
  if (state && state.canvas && state.w > 300 && state.statusDisplay === 'none') { booted = true; break; }
}
console.log('BOOTED', booted);
await sleep(3000);
await shot('web-01-title.png');

await click(0.776, 0.621); // 新しく始める
await sleep(2500);
await shot('web-02-mountains.png');

await click(0.753, 0.398); // この山を登る (富士山)
await sleep(2500);
await shot('web-03-preparation.png');

await click(0.788, 0.920); // 出発する
await sleep(4000);
await shot('web-04-expedition.png');

const idb = await evaluate(`(async () => {
  const out = { dbs: [] };
  const dbs = await indexedDB.databases();
  for (const info of dbs) {
    const entry = { name: info.name, version: info.version, stores: {} };
    const db = await new Promise((res, rej) => {
      const r = indexedDB.open(info.name);
      r.onsuccess = () => res(r.result); r.onerror = () => rej(r.error);
    });
    for (const storeName of Array.from(db.objectStoreNames)) {
      const keys = await new Promise((res, rej) => {
        const tx = db.transaction(storeName, 'readonly');
        const req = tx.objectStore(storeName).getAllKeys();
        req.onsuccess = () => res(req.result.map(String).slice(0, 20)); req.onerror = () => rej(req.error);
      });
      entry.stores[storeName] = keys;
    }
    db.close();
    out.dbs.push(entry);
  }
  return out;
})()`);
console.log('INDEXEDDB', JSON.stringify(idb));

await cmd('Page.reload');
let rebooted = false;
for (let i = 0; i < 30; i++) {
  await sleep(3000);
  const state = await evaluate(`(() => {
    const c = document.querySelector('canvas');
    const status = document.getElementById('status');
    return { canvas: !!c, statusDisplay: status ? getComputedStyle(status).display : 'none' };
  })()`);
  if (state && state.canvas && state.statusDisplay === 'none') { rebooted = true; break; }
}
console.log('REBOOTED', rebooted);
await sleep(3000);
await shot('web-05-title-after-reload.png');

await click(0.776, 0.558); // 続きから始める
await sleep(4000);
await shot('web-06-continued.png');

ws.close();
console.log('DONE');
