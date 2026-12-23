// Compare the local and central headers, including empty entries that some readers skip.
const fs = require('node:fs');
const assert = require('node:assert/strict');
const b = fs.readFileSync(process.argv[2] || 'entry/src/main/resources/rawfile/local-dsh.zip');
const end = b.length - 22;
assert.equal(b.readUInt32LE(end),0x06054b50);
const count = b.readUInt16LE(end+10);
let pos = b.readUInt32LE(end+16);
for(let n=0;n<count;n++) {
  assert.equal(b.readUInt32LE(pos),0x02014b50);
  const offset = b.readUInt32LE(pos+42), len = b.readUInt16LE(pos+28);
  const name = b.toString('utf8',pos+46,pos+46+len);
  assert.equal(b.readUInt32LE(offset),0x04034b50,name);
  assert.equal(b.readUInt16LE(offset+26),len,name);
  assert.equal(b.toString('utf8',offset+30,offset+30+len),name);
  assert.equal(b.readUInt16LE(offset+8),b.readUInt16LE(pos+10),name);
  if (!(b[offset+6]&8)) {
    for(const k of [0,4,8]) assert.equal(b.readUInt32LE(offset+14+k),b.readUInt32LE(pos+16+k),name);
  }
  pos += 46 + len + b.readUInt16LE(pos+30) + b.readUInt16LE(pos+32);
}
assert.equal(pos,end);
console.log(count,'consistent kernel ZIP entries');
