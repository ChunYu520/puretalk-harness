// Node 24: real .ptk bytes/signatures, actual ArkTS control flow, simulated phone I/O.
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { createHash, createPublicKey, verify } = require('node:crypto');
const { stripTypeScriptTypes } = require('node:module');
const { resolve } = require('node:path');
const root = resolve(__dirname, '../..');
const native = resolve(root, 'entry/src/main/ets/kuikly/native');
const version = process.argv[3] || require('./package.json').dependencies['@deepseek-ai/dsh'];
const pkg = readFileSync(process.argv[2] || resolve(root, 'entry/build/default/outputs/default', 'PureTalk-' + version + '.ptk'));
const actionsKey = readFileSync(resolve(native, 'DshActionsKey.ets'), 'utf8').split("'")[1];
const key = readFileSync(resolve(native, 'DshKernelKey.ets'), 'utf8').split("'")[1];
const signedHash = createHash('sha256').update(pkg.subarray(512)).digest('hex');
if (!process.argv[2]) assert.equal(signedHash, createHash('sha256').update(readFileSync(resolve(root, 'entry/src/main/resources/rawfile/local-dsh.zip'))).digest('hex'));
const code = readFileSync(resolve(native, 'DshKernelImport.ets'), 'utf8').replace(/^import .*$/gm, '').replace('export class', 'class');
const load = Function('fs','cryptoFramework','KERNEL_KEY','ACTIONS_KERNEL_KEY','DSH_SHA256','DSH_VERSION','utf8Encode','utf8Decode',
  'decodeBase64Std','bytesToHex','pathExists','zlib',stripTypeScriptTypes(code) + '\nreturn DshKernelImport;');
const crypto = {
  createAsyKeyGenerator: () => ({ convertKey: ({data}) => ({pubKey: createPublicKey({key:data,format:'der',type:'spki'})}) }),
  createVerify() {
    let pub;
    return { init(k) { pub = k; }, verify: (m, s) => verify('sha256', m.data, pub, s.data) };
  },
  createMd: () => {
    const md = createHash('sha256');
    return { update: ({data}) => md.update(data), digest: () => ({data:md.digest()}) };
  }
};
let position, extractions = 0;
const files = new Map();
const fs = {
  OpenMode: {}, stat: () => ({size:pkg.length}), open(path) {
    if (path.endsWith('.zip')) return {fd:2};
    position = 0;
    return {fd:1};
  },
  read(fd, data, options) {
    const count = pkg.copy(Buffer.from(data), 0, position, position + (options?.length ?? data.byteLength));
    position += count;
    return count;
  },
  write: (fd, data, options) => options.length, close() {}, fsyncSync() {}, closeSync() {},
  openSync: path => ({fd:path}), writeSync(path, value) { files.set(path,value); return value.length; },
  readTextSync: path => files.get(path), unlinkSync: path => files.delete(path),
  mkdirSync: path => files.set(path, true),
  async rmdir(path) { for (const name of files.keys()) if (name.startsWith(path)) files.delete(name); },
  renameSync(a,b) {
    for (const [name,value] of [...files]) if (name.startsWith(a)) {
      files.delete(name);
      files.set(b + name.slice(a.length), value);
    }
  }
};
const zlib = { async decompressFile(zip,dir) {
  extractions++;
  for (const f of ['/bootstrap.cjs','/transport.cjs','/node_modules/@deepseek-ai/dsh/lib/bin.js',
    '/node_modules/ohdsh-api-facade/lib/index.js']) files.set(dir + f, true);
  files.set(dir + '/node_modules/@deepseek-ai/dsh/package.json', JSON.stringify({version}));
} };
function runtime(hash) {
  return load(fs,crypto,key,actionsKey,hash,version,s=>Buffer.from(s),b=>new TextDecoder('utf8',{fatal:true}).decode(b),
    s=>Buffer.from(s,'base64'),b=>b.toString('hex'),path=>files.has(path),zlib);
}
async function check() {
  const base = '0'.repeat(64);
  const dir = '/test/local-dsh';
  const host = runtime(base);
  const install = () => host.install(dir, 'test', process.argv[2] ? version : '');
  await assert.rejects(host.install(dir,'test',process.argv[2] ? '0.3.99' : version), /签名/);
  for (const index of [0, 120, pkg.length - 1]) {
    pkg[index] ^= 1;
    await assert.rejects(install());
    pkg[index] ^= 1;
  }
  assert.equal(extractions, 0);
  await runtime(signedHash).install(dir,'same');
  assert.equal(extractions, 0);
  await install();
  assert.equal(extractions, 1);
  assert.equal(host.running.hash,base);
  assert.equal((await host.select(dir)).hash,signedHash);
  host.ready(dir);
  assert.equal((await runtime(base).select(dir)).hash,signedHash);
  // No ready notification simulates a crash before the next successful startup.
  assert.equal((await runtime(base).select(dir)).hash,base);
  await runtime(base).install(dir, 'restore');
  host.restore({filesDir:'/test'});
  assert.equal((await runtime(base).select(dir)).hash,base);
  console.log('Verified .ptk signature and SHA-256. Simulated import, tampering, activation, rollback and restore passed.');
}
check().catch(error => { console.error(error); process.exitCode = 1; });
