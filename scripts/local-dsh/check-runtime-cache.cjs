// Run the ArkTS cache-selection code with an in-memory filesystem. No phone data is opened.
const { readFileSync } = require('node:fs');
const { resolve } = require('node:path');
const { stripTypeScriptTypes } = require('node:module');
const assert = require('node:assert/strict');
const source = readFileSync(resolve(__dirname, '../../entry/src/main/ets/kuikly/native/DshLocalHost.ets'), 'utf8');
async function checkLinkFallback() {
  const shim = source.split('const NODE_SHIM = `')[1].split("require('./bootstrap.cjs');")[0];
  const denied = () => { throw Object.assign(new Error('link denied'), { code: 'EACCES' }); };
  const storage = new Map([['staged', 'PT103_ATTACHMENT_A145']]);
  const copy = (src, dest, flags) => {
    assert.equal(flags, 1);
    if (storage.has(dest)) throw Object.assign(new Error('exists'), { code: 'EEXIST' });
    storage.set(dest, storage.get(src));
  };
  const regular = () => ({ isFile: () => true });
  const mock = { constants: { COPYFILE_EXCL: 1 }, linkSync: denied, lstatSync: regular, copyFileSync: copy,
    openSync: () => 3, fsyncSync() {}, closeSync() {}, promises: {
      link: denied, lstat: regular, copyFile: copy, open: async () => ({ async sync() {}, async close() {} })
    } };
  Function('require', shim)(name => name === 'node:fs' ? mock : { syncBuiltinESMExports() {} });
  mock.linkSync('staged', 'first');
  await mock.promises.link('staged', 'second');
  await assert.rejects(mock.promises.link('staged', 'first'), { code: 'EEXIST' });
  assert.equal(storage.size, 3);
  assert.equal(storage.get('second'), 'PT103_ATTACHMENT_A145');
  assert.equal(storage.get('staged'), storage.get('first'));
  console.log('Link fallback simulation passed: source preserved, no overwrite.');
}
const start = source.indexOf('  private static async prepareAndStart');
const end = source.indexOf('  private static async reportTransportStatus');
assert.ok(start > 0 && end > start);
const dir = '/test/local-dsh';
const previous = dir + '/0.2.2-rc.5-230001001';
const files = new Set([dir, dir + '/profile', dir + '/workspace', dir + '/0.2.2-rc.5-42']);
function populate(path) {
  for (const name of ['', '/bootstrap.cjs', '/node_modules/@deepseek-ai/dsh/lib/bin.js',
    '/node_modules/@deepseek-ai/dsh/package.json']) files.add(path + name);
}
populate(previous);
files.add(previous + '/.prepared');
const fs = {
  OpenMode: {}, WhenceType: {}, lseek() {}, closeSync() {}, writeSync() {},
  openSync(path) { files.add(path); return { fd: 2 }; },
  read: async () => 1, write: async () => 1,
  mkdirSync(path) { files.add(path); },
  readTextSync: () => '{"port":3010,"token":"synthetic"}',
  unlinkSync(path) { files.delete(path); },
  listFile: async () => [...files].map(s => s.slice(dir.length + 1)).filter(s => s && !s.includes('/')),
  lstat: async () => ({ isDirectory: () => true }),
  async rmdir(path) {
    for (const entry of files) if (entry === path || entry.startsWith(path + '/')) files.delete(entry);
  },
  renameSync(from, to) {
    for (const entry of [...files]) if (entry === from || entry.startsWith(from + '/')) {
      files.delete(entry);
      files.add(to + entry.slice(from.length));
    }
  }
};
let extractions = 0, fail = false;
const zlib = { async decompressFile(_, path) {
  extractions++;
  if (fail) throw new Error('interrupted');
  populate(path);
} };
async function launch(id) {
  const runtime = 'runtime-' + id.repeat(64);
  const Host = Function('RUNTIME', 'fs', 'zlib', 'pathExists', 'nativeEntry', 'hilog',
    "const ARCHIVE='local-dsh.zip', DSH_VERSION='test', DSH_SHA256=RUNTIME.slice(8), STARTUP_TIMEOUT_MS=2000, NODE_SHIM='';" +
    "const DshKernelImport={running:{hash:DSH_SHA256},select:()=>({hash:DSH_SHA256,version:DSH_VERSION}),ready(){}};" +
    stripTypeScriptTypes('class DshLocalHost { static reportTransportStatus() {}\n' + source.slice(start, end) + '}') +
    ';return DshLocalHost')(runtime, fs, zlib, path => files.has(path),
      { localDshState: () => 0, startLocalDsh() { files.add(dir + '/startup.json'); return 1; } },
      { info() {}, warn() {} });
  await Host.prepareAndStart({ filesDir: '/test', resourceManager: {
    getRawFdSync: () => ({ fd: 1, offset: 0, length: 1 }), closeRawFdSync() {}
  } });
  await new Promise(done => setImmediate(done));
  return dir + '/' + runtime;
}
async function check() {
  await checkLinkFallback();
  const first = await launch('a');
  await launch('a');
  assert.equal(extractions, 1);
  assert.ok(!files.has(previous) && files.has(first));
  fail = true;
  await assert.rejects(launch('b'), /interrupted/);
  assert.ok(files.has(first) && !files.has(dir + '/local-dsh.zip'));
  fail = false;
  const next = await launch('b');
  await launch('b');
  assert.equal(extractions, 3);
  assert.ok(!files.has(first) && files.has(next));
  for (const name of ['profile', 'workspace', '0.2.2-rc.5-42']) assert.ok(files.has(dir + '/' + name));
  console.log('Cache simulation passed: reuse, same-length upgrade, failure recovery, scoped retirement.');
}
check().catch(error => { console.error(error); process.exitCode = 1; });
