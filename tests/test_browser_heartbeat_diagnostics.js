'use strict';

const assert = require('assert').strict;
const fs = require('fs');
const vm = require('vm');
const source = fs.readFileSync('www/app.js', 'utf8');
const flush = () => new Promise(resolve => setImmediate(resolve));

function createPage(search, storage = new Map()) {
  const requests = [], intervals = [], elements = new Map(), listeners = new Map();
  const listen = (kind, fn) => listeners.set(kind, fn);
  const window = {
    location: {search}, addEventListener: listen,
    sessionStorage: {
      getItem: key => storage.get(key) || null,
      setItem: (key, value) => storage.set(key, value)
    }
  };
  const document = {
    visibilityState: 'visible', addEventListener: listen, querySelectorAll: () => [],
    getElementById(id) {
      if (!elements.has(id)) elements.set(id, {addEventListener() {}});
      return elements.get(id);
    }
  };
  let elapsed = 0;
  const context = vm.createContext({
    window, document, URLSearchParams,
    performance: {now: () => ++elapsed},
    fetch: (path, options) => new Promise((resolve, reject) => requests.push({path, options, resolve, reject})),
    setInterval: (fn, ms) => intervals.push({fn, ms})
  });
  vm.runInContext(source, context, 'www/app.js');
  vm.runInContext('render = () => {};', context);
  return {requests, intervals, listeners, document, window, storage};
}

function respond(request, data, status = 200) {
  request.resolve({ok: status === 200, status, json: async () => data});
}

async function run() {
  const off = createPage('');
  respond(off.requests[0], {station: 1});
  await flush();
  assert.equal(off.requests[1].options.headers, undefined);
  assert.equal(off.window.unitOpsHeartbeatDiagnostics, undefined);
  respond(off.requests[1], {data: {}});
  await flush();
  assert.equal(off.intervals.length, 1);
  assert.equal(off.intervals[0].ms, 1200);

  const page = createPage('?heartbeatDiagnostics=1');
  respond(page.requests[0], {station: 2});
  await flush();
  const first = page.requests[1];
  const id = first.options.headers['X-UnitOps-Poll-Id'];
  assert.ok(/^[a-z0-9]+-[a-z0-9]+-2$/.test(id));
  assert.equal(first.options.headers['X-UnitOps-Page-Visibility'], 'visible');
  respond(first, {data: null}, 200);
  await flush();
  const poll = page.intervals.find(x => x.ms === 1200).fn;
  page.document.visibilityState = 'hidden';
  page.listeners.get('visibilitychange')();
  poll();
  poll();
  assert.equal(page.requests[2].options.headers['X-UnitOps-Page-Visibility'], 'hidden');
  assert.notEqual(page.requests[2].options.headers['X-UnitOps-Poll-Id'], page.requests[3].options.headers['X-UnitOps-Poll-Id']);
  page.requests[2].reject(new Error('synthetic fetch error text'));
  respond(page.requests[3], {error: 'fixture session expired'}, 401);
  poll();
  page.requests[4].resolve({status: 200, json: async () => { throw new SyntaxError('invalid JSON'); }});
  await flush();
  page.listeners.get('offline')();
  const events = page.window.unitOpsHeartbeatDiagnostics();
  const ended = events.filter(x => x.kind === 'request_end');
  assert.equal(ended.find(x => x.request_id === id).outcome, 'waiting');
  assert.equal(ended.find(x => x.outcome === 'fetch_error').status, null);
  assert.equal(ended.find(x => x.outcome === 'http_error').status, 401);
  assert.equal(ended.find(x => x.outcome === 'json_error').status, 200);
  assert.ok(ended.every(x => x.duration_ms >= 0));
  const saved = Array.from(page.storage.values())[0];
  assert.ok(saved.includes('offline'));
  assert.ok(!saved.includes('fixture session expired') && !saved.includes('synthetic fetch error text'));

  const reloaded = createPage('?heartbeatDiagnostics=1', page.storage);
  assert.ok(reloaded.window.unitOpsHeartbeatDiagnostics().some(x => x.request_id === id));
  for (let n = 0; n < 400; ++n) reloaded.listeners.get('online')();
  assert.equal(reloaded.window.unitOpsHeartbeatDiagnostics().length, 300);
  console.log('PASS browser diagnostics off/on, ID correlation, overlap, HTTP/fetch/JSON outcomes, storage and buffer limits');
}

run().catch(error => { console.error(error); process.exitCode = 1; });
