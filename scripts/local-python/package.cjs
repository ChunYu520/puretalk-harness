// Input: checksum-verified VMware CPython 3.12.0 WASI archive extracted to .hvigor/py104.
const fs = require('node:fs'), assert = require('node:assert/strict'), crypto = require('node:crypto');
const base = '.hvigor/py104/';
const dest = 'entry/src/main/resources/rawfile/python/';
assert.equal(crypto.createHash('sha256').update(fs.readFileSync(base+'python.tgz')).digest('hex'),
  '6c1cddbb69ae09e87eee2906bdc70539bff5f2969818a6f8457d4e6a6eb67d4d');
const original = fs.readFileSync(base+'bin/python-3.12.0.wasm');
const zip = fs.readFileSync(base+'usr/local/lib/python312.zip');
assert.equal(crypto.createHash('sha256').update(original).digest('hex'),
  '5ce0cbeb843e6e5abf2d50c7158002e8333c26a40fbe27a7a52e66ee48cf64a8');
assert.equal(crypto.createHash('sha256').update(zip).digest('hex'),
  '74130c400ba5b818bf58bfc2f41fc075f4350cbb13e53099c84e9c0494ec5444');
// Only this exact release. Strip trailing DWARF and explicitly cap memory at 1024 pages.
assert.equal(original.subarray(14004,14010).toString('hex'),'05040100a001');
assert.equal(original[9641078],0);
const wasm = Buffer.concat([original.subarray(0,14004),Buffer.from('05060101a0018008','hex'),original.subarray(14010,9641078)]);
assert(WebAssembly.validate(wasm));
fs.mkdirSync(dest,{recursive:true});
fs.writeFileSync(dest+'runtime.js',"const wasm64='"+wasm.toString('base64')+"', zip64='"+zip.toString('base64')+"';\n");
console.log({wasm:wasm.length,stdlib:zip.length,resource:fs.statSync(dest+'runtime.js').size});
