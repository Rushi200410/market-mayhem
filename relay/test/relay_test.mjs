// Runs the relay's Room logic in plain Node with a tiny fake of the
// Cloudflare runtime. It checks the forwarding rules, not Cloudflare itself.
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync, mkdtempSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
let src = readFileSync(join(here, '../src/index.js'), 'utf8');
src = src.replace(
  'import { DurableObject } from "cloudflare:workers";',
  'class DurableObject { constructor(ctx, env) { this.ctx = ctx; this.env = env; } }',
);
const dir = mkdtempSync(join(tmpdir(), 'relay-'));
writeFileSync(join(dir, 'index.mjs'), src);

class FakeSocket {
  constructor() { this.sent = []; this.closed = null; this.attachment = null; this.accepted = false; }
  accept() { this.accepted = true; }
  send(m) { if (this.closed) throw new Error('closed'); this.sent.push(m); }
  close(code, reason) { this.closed = { code, reason }; }
  serializeAttachment(a) { this.attachment = a; }
  deserializeAttachment() { return this.attachment; }
}
globalThis.WebSocketPair = class { constructor() { this[0] = new FakeSocket(); this[1] = new FakeSocket(); } };
globalThis.Response = class { constructor(body, init = {}) { this.body = body; this.status = init.status ?? 200; this.webSocket = init.webSocket; } };

const { Room, MAX_PLAYERS } = await import(join(dir, 'index.mjs'));

function makeRoom() {
  const sockets = [];
  const tags = new Map();
  const ctx = {
    acceptWebSocket(ws, t) { ws.accepted = true; sockets.push(ws); tags.set(ws, t); },
    getWebSockets(tag) { return sockets.filter((s) => !s.closed && tags.get(s).includes(tag)); },
    getTags(ws) { return tags.get(ws) ?? []; },
  };
  const room = new Room(ctx, {});
  const connect = (role) => room.fetch({ url: `https://x/room/ABC123?role=${role}` });
  return { room, connect, sockets };
}

// The server end of a connection is the one the room accepted (or refused).
async function open(r, role) {
  const before = r.sockets.length;
  const res = await r.connect(role);
  const server = r.sockets.length > before ? r.sockets[r.sockets.length - 1] : null;
  return { res, server, client: res.webSocket };
}

let passed = 0;
async function test(name, fn) { await fn(); passed++; console.log('ok -', name); }

await test('host connects and is told the room is ready', async () => {
  const r = makeRoom();
  const h = await open(r, 'host');
  assert.equal(h.res.status, 101);
  assert.deepEqual(JSON.parse(h.server.sent[0]), { r: 'hosted' });
});

await test('a second host with the same code is refused', async () => {
  const r = makeRoom();
  await open(r, 'host');
  const second = await open(r, 'host');
  assert.equal(second.server, null);
  const refused = second.res.webSocket;
  assert.equal(refused.sent.length + 0, 0); // the client end gets nothing directly
});

await test('a player with no host is refused', async () => {
  const r = makeRoom();
  const p = await open(r, 'player');
  assert.equal(p.server, null);
  assert.equal(r.sockets.length, 0);
});

await test('player messages reach the host wrapped, host replies reach the player raw', async () => {
  const r = makeRoom();
  const h = await open(r, 'host');
  const p = await open(r, 'player');
  const open1 = JSON.parse(h.server.sent[1]);
  assert.equal(open1.r, 'open');
  const id = open1.c;

  await r.room.webSocketMessage(p.server, '{"t":"join"}');
  assert.deepEqual(JSON.parse(h.server.sent[2]), { r: 'msg', c: id, d: '{"t":"join"}' });

  await r.room.webSocketMessage(h.server, JSON.stringify({ r: 'msg', c: id, d: '{"t":"welcome"}' }));
  assert.deepEqual(p.server.sent, ['{"t":"welcome"}']);
});

await test('host messages go only to the addressed player', async () => {
  const r = makeRoom();
  const h = await open(r, 'host');
  const a = await open(r, 'player');
  const b = await open(r, 'player');
  const idA = JSON.parse(h.server.sent[1]).c;
  await r.room.webSocketMessage(h.server, JSON.stringify({ r: 'msg', c: idA, d: 'hi' }));
  assert.deepEqual(a.server.sent, ['hi']);
  assert.deepEqual(b.server.sent, []);
});

await test('a player cannot impersonate the host protocol', async () => {
  const r = makeRoom();
  const h = await open(r, 'host');
  const a = await open(r, 'player');
  const b = await open(r, 'player');
  const idB = JSON.parse(h.server.sent[2]).c;
  await r.room.webSocketMessage(a.server, JSON.stringify({ r: 'msg', c: idB, d: 'evil' }));
  assert.deepEqual(b.server.sent, []); // it was wrapped and sent to the host instead
  assert.equal(JSON.parse(h.server.sent.at(-1)).r, 'msg');
});

await test('kick closes one player', async () => {
  const r = makeRoom();
  const h = await open(r, 'host');
  const a = await open(r, 'player');
  const idA = JSON.parse(h.server.sent[1]).c;
  await r.room.webSocketMessage(h.server, JSON.stringify({ r: 'kick', c: idA }));
  assert.ok(a.server.closed);
});

await test('player leaving tells the host', async () => {
  const r = makeRoom();
  const h = await open(r, 'host');
  const a = await open(r, 'player');
  const idA = JSON.parse(h.server.sent[1]).c;
  await r.room.webSocketClose(a.server);
  assert.deepEqual(JSON.parse(h.server.sent.at(-1)), { r: 'close', c: idA });
});

await test('host leaving disconnects every player', async () => {
  const r = makeRoom();
  const h = await open(r, 'host');
  const a = await open(r, 'player');
  const b = await open(r, 'player');
  await r.room.webSocketClose(h.server);
  assert.ok(a.server.closed && b.server.closed);
});

await test('room is limited to MAX_PLAYERS', async () => {
  const r = makeRoom();
  await open(r, 'host');
  for (let i = 0; i < MAX_PLAYERS; i++) {
    const p = await open(r, 'player');
    assert.ok(p.server, 'player ' + i + ' should fit');
  }
  const extra = await open(r, 'player');
  assert.equal(extra.server, null);
});

await test('oversized messages are rejected', async () => {
  const r = makeRoom();
  const h = await open(r, 'host');
  const a = await open(r, 'player');
  await r.room.webSocketMessage(a.server, 'x'.repeat(70 * 1024));
  assert.ok(a.server.closed);
  assert.equal(h.server.sent.length, 2); // hosted + open only
});

console.log(`\n${passed} relay tests passed`);
