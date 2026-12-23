'use strict';

// The HarmonyOS app sandbox rejects io_uring. Make this pinned libuv build use its epoll fallback.
const fs = require('node:fs');
const { createHash } = require('node:crypto');

const [, , input, output] = process.argv;
const binary = fs.readFileSync(input);
const expected = 'f2ebd0bdbe969d0c5013f92d2fc4e7267ea3b0d6f682abdbd007593239e9fa05';
if (createHash('sha256').update(binary).digest('hex') !== expected) {
  throw new Error('The libuv compatibility patch requires the verified Node.js 24.20.0 ARM64 binary.');
}

// Addresses are from the pinned ELF's executable segment and syscall@plt symbol.
const segmentOffset = 0x3b24000;
const segmentLength = 0x2fd47e0;
const virtualAddressDelta = 0x1000;
const syscallPlt = 0x6ab9540;
const ringNumbers = new Set([0x52803520, 0x52803540, 0x52803560]);
const calls = [];
for (let offset = segmentOffset; offset < segmentOffset + segmentLength - 28; offset += 4) {
  if (!ringNumbers.has(binary.readUInt32LE(offset))) continue;
  for (let next = offset + 4; next <= offset + 28; next += 4) {
    const instruction = binary.readUInt32LE(next);
    if (instruction >>> 26 !== 0b100101) continue;
    const displacement = (instruction << 6) >> 4;
    if (next + virtualAddressDelta + displacement === syscallPlt) calls.push(next);
    break;
  }
}
if (calls.length !== 17) throw new Error('Unexpected io_uring call layout; refusing to alter libnode.');
for (const call of calls) binary.writeUInt32LE(0x92800000, call); // mov x0, #-1
fs.writeFileSync(output, binary);
