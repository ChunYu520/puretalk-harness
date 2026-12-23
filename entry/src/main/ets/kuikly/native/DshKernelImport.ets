import { common } from '@kit.AbilityKit';
import { picker } from '@kit.CoreFileKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import fs from '@ohos.file.fs';
import zlib from '@ohos.zlib';
import { bytesToHex, decodeBase64Std, utf8Decode, utf8Encode } from './DshBytes';
import { pathExists } from './DshOhosContext';
import { KERNEL_KEY } from './DshKernelKey';
import { ACTIONS_KERNEL_KEY } from './DshActionsKey';
import { DSH_SHA256, DSH_VERSION } from './DshRuntimeId';

interface KernelInfo {
  version: string;
  hash: string;
}

const HEADER = 512;
const MAX_ZIP = 300 * 1024 * 1024;
const POINTER = '/kernel-choice';
const TRIAL = '/kernel-trial';
const BUNDLED: KernelInfo = { version: DSH_VERSION, hash: DSH_SHA256 };

async function verifyHeader(fields: string[], key: string): Promise<boolean> {
  const keys = await cryptoFramework.createAsyKeyGenerator('RSA2048').convertKey({ data: decodeBase64Std(key) }, null);
  const verify = cryptoFramework.createVerify('RSA2048|PKCS1|SHA256');
  await verify.init(keys.pubKey);
  return await verify.verify({ data: utf8Encode(fields.slice(0, 4).join('|')) }, { data: decodeBase64Std(fields[4]) });
}

async function authenticate(header: string, online: boolean = false): Promise<KernelInfo> {
  const fields = header.split('|');
  if (fields.length !== 5 || fields[0] !== 'PTK1' || fields[1] !== 'puretalk-ohos-arm64-v1' ||
    !/^\d+\.\d+\.\d+(-[a-zA-Z0-9.-]+)?$/.test(fields[2]) || !/^[0-9a-f]{64}$/.test(fields[3]) ||
    !/^[A-Za-z0-9+/]{342}==$/.test(fields[4])) throw new Error('格式或平台不匹配，请选择 PureTalk 签名的 .ptk 包');
  if (!await verifyHeader(fields, ACTIONS_KERNEL_KEY) && (online || !await verifyHeader(fields, KERNEL_KEY))) {
    throw new Error('内核签名无效，已拒绝导入');
  }
  return { version: fields[2], hash: fields[3] };
}

function removeFile(file: string): void {
  if (pathExists(file)) fs.unlinkSync(file);
}

function writeMarker(path: string, text: string): void {
  const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.WRITE_ONLY);
  try {
    if (fs.writeSync(file.fd, text) !== text.length) throw new Error('内核状态未完整写入');
    fs.fsyncSync(file.fd);
  } finally {
    fs.closeSync(file);
  }
}

function prepared(dir: string, version: string): boolean {
  if (!pathExists(dir + '/bootstrap.cjs') || !pathExists(dir + '/transport.cjs') ||
    !pathExists(dir + '/node_modules/@deepseek-ai/dsh/lib/bin.js') ||
    !pathExists(dir + '/node_modules/ohdsh-api-facade/lib/index.js')) return false;
  const pkg = JSON.parse(fs.readTextSync(dir + '/node_modules/@deepseek-ai/dsh/package.json')) as Record<string, Object>;
  return pkg['version'] === version;
}

export class DshKernelImport {
  static running: KernelInfo = BUNDLED;
  static pending: string = '';
  static notice: string = '';
  static busy: boolean = false;
  static cleaning: Promise<void> = Promise.resolve();

  static async select(root: string): Promise<KernelInfo> {
    DshKernelImport.running = BUNDLED;
    const file = root + POINTER;
    if (!pathExists(file)) return BUNDLED;
    try {
      if (pathExists(root + TRIAL)) throw new Error('上次试启动未完成');
      const lines = fs.readTextSync(file).split('\n');
      if (lines[0] !== DSH_SHA256) throw new Error('内置内核已更新');
      const info = await authenticate(lines[1]);
      const dir = root + '/runtime-' + info.hash;
      if (!pathExists(dir + '/.prepared') || !prepared(dir, info.version)) throw new Error('资源不完整');
      writeMarker(root + TRIAL, info.hash);
      DshKernelImport.running = info;
      return info;
    } catch (_) {
      removeFile(file);
      removeFile(root + TRIAL);
      DshKernelImport.notice = '已回到内置内核，之前的导入包未启用';
      return BUNDLED;
    }
  }

  static ready(root: string): void {
    removeFile(root + TRIAL);
  }

  static restore(context: common.UIAbilityContext): void {
    const root = context.filesDir + '/local-dsh';
    removeFile(root + POINTER);
    removeFile(root + TRIAL);
    DshKernelImport.pending = DshKernelImport.running.hash === DSH_SHA256 ? '' : '内置 ' + DSH_VERSION;
    DshKernelImport.notice = DshKernelImport.pending ? '下次完整启动恢复内置内核' : '已取消待启用的内核';
  }

  static async pick(context: common.UIAbilityContext): Promise<void> {
    if (DshKernelImport.busy) return;
    DshKernelImport.busy = true;
    try {
      const uris = await new picker.DocumentViewPicker(context).select({ maxSelectNumber: 1 });
      if (!uris.length) return;
      await DshKernelImport.cleaning;
      await DshKernelImport.install(context.filesDir + '/local-dsh', uris[0]);
    } finally {
      DshKernelImport.busy = false;
    }
  }

  static async install(root: string, uri: string, expected: string = ''): Promise<void> {
    const zip = root + '/kernel-import.zip';
    const staging = root + '/.import-staging';
    const source = await fs.open(uri, fs.OpenMode.READ_ONLY);
    try {
      const size = (await fs.stat(source.fd)).size;
      if (size <= HEADER || size > MAX_ZIP + HEADER) throw new Error('内核包大小无效，压缩包上限 300 MB');
      const head = new ArrayBuffer(HEADER);
      if (await fs.read(source.fd, head) !== HEADER) throw new Error('内核包文件头不完整');
      const header = utf8Decode(new Uint8Array(head)).trimEnd();
      const info = await authenticate(header, expected.length > 0);
      if (expected && info.version !== expected) throw new Error('内核签名版本与发布版本不一致');
      const digest = cryptoFramework.createMd('SHA256');
      const out = await fs.open(zip, fs.OpenMode.WRITE_ONLY | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      try {
        const buffer = new ArrayBuffer(1024 * 1024);
        let remaining = size - HEADER;
        while (remaining > 0) {
          const length = await fs.read(source.fd, buffer, { length: Math.min(buffer.byteLength, remaining) });
          if (length <= 0 || await fs.write(out.fd, buffer, { length: length }) !== length) {
            throw new Error('内核包未完整写入');
          }
          await digest.update({ data: new Uint8Array(buffer, 0, length) });
          remaining -= length;
        }
      } finally {
        await fs.close(out);
      }
      if (bytesToHex((await digest.digest()).data) !== info.hash) throw new Error('内核包校验失败，文件可能已损坏');
      if (info.hash === DshKernelImport.running.hash) {
        DshKernelImport.notice = '已通过校验，当前正在使用该内核';
        return;
      }
      if (info.hash === DSH_SHA256) {
        removeFile(root + POINTER);
        DshKernelImport.pending = '内置 ' + DSH_VERSION;
      } else {
        const target = root + '/runtime-' + info.hash;
        if (pathExists(staging)) await fs.rmdir(staging);
        fs.mkdirSync(staging);
        await zlib.decompressFile(zip, staging);
        if (!prepared(staging, info.version)) throw new Error('内核结构不完整或版本不符');
        writeMarker(staging + '/.prepared', info.hash);
        if (!pathExists(target)) fs.renameSync(staging, target);
        else if (!pathExists(target + '/.prepared') || !prepared(target, info.version)) throw new Error('旧缓存不完整');
        const temp = root + POINTER + '.tmp';
        writeMarker(temp, DSH_SHA256 + '\n' + header);
        fs.renameSync(temp, root + POINTER);
        DshKernelImport.pending = info.version;
      }
      DshKernelImport.notice = '导入成功。请先保存草稿，完全退出应用后重新打开';
    } finally {
      await fs.close(source);
      removeFile(zip);
      if (pathExists(staging)) await fs.rmdir(staging);
    }
  }
}
