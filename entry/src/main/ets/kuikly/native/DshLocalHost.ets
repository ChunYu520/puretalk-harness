import common from '@ohos.app.ability.common';
import fs from '@ohos.file.fs';
import zlib from '@ohos.zlib';
import nativeEntry from 'libentry.so';
import { pathExists } from './DshOhosContext';
import { DSH_SHA256, DSH_VERSION } from './DshRuntimeId';
import { DshKernelImport } from './DshKernelImport';
import hilog from '@ohos.hilog';

export interface LocalDshEndpoint {
  port: number;
  token: string;
}

interface StartupResult {
  port?: number;
  token?: string;
  error?: string;
}

const ARCHIVE = 'local-dsh.zip';
const RUNTIME = 'runtime-' + DSH_SHA256;
const STARTUP_TIMEOUT_MS = 120000;

// A link must leave its source in place: DSH unlinks the staging name after publication.
// Exclusive copies preserve the existing EEXIST/digest checks on HarmonyOS.
const NODE_SHIM = `'use strict';
const fs = require('node:fs');
function fallback(error) {
  return !!error && ['EACCES', 'EPERM', 'ENOSYS', 'EXDEV'].includes(error.code);
}
const linkSync = fs.linkSync.bind(fs);
fs.linkSync = function (target, destination) {
  try { return linkSync(target, destination); }
  catch (error) {
    if (!fallback(error)) throw error;
    if (!fs.lstatSync(target).isFile()) throw error;
    fs.copyFileSync(target, destination, fs.constants.COPYFILE_EXCL);
    const fd = fs.openSync(destination, 'r');
    try { fs.fsyncSync(fd); } finally { fs.closeSync(fd); }
  }
};
const promiseLink = fs.promises.link.bind(fs.promises);
fs.promises.link = async function (target, destination) {
  try { return await promiseLink(target, destination); }
  catch (error) {
    if (!fallback(error)) throw error;
    if (!(await fs.promises.lstat(target)).isFile()) throw error;
    await fs.promises.copyFile(target, destination, fs.constants.COPYFILE_EXCL);
    const file = await fs.promises.open(destination, 'r');
    try { await file.sync(); } finally { await file.close(); }
  }
};
require('node:module').syncBuiltinESMExports();
require('./bootstrap.cjs');
`;

function pause(duration: number): Promise<void> {
  return new Promise<void>(resolve => setTimeout(resolve, duration));
}

export class DshLocalHost {
  private static startup: Promise<LocalDshEndpoint> | undefined;

  static start(context: common.UIAbilityContext): Promise<LocalDshEndpoint> {
    if (DshLocalHost.startup === undefined) {
      DshLocalHost.startup = DshLocalHost.prepareAndStart(context).catch((error: Error) => {
        DshLocalHost.startup = undefined;
        throw error;
      });
    }
    return DshLocalHost.startup;
  }

  private static async prepareAndStart(context: common.UIAbilityContext): Promise<LocalDshEndpoint> {
    const dataDir = `${context.filesDir}/local-dsh`;
    if (!pathExists(dataDir)) fs.mkdirSync(dataDir, true);
    const startupFile = `${dataDir}/startup.json`;
    if (nativeEntry.localDshState() === 2) throw new Error('本机 DSH 已退出，请重新打开应用。');

    if (nativeEntry.localDshState() === 0) {
      const kernel = await DshKernelImport.select(dataDir);
      const source = context.resourceManager.getRawFdSync(ARCHIVE);
      const packageDir = `${dataDir}/runtime-${kernel.hash}`;
      const archiveFile = `${dataDir}/${ARCHIVE}`;
      try {
        const ready = pathExists(`${packageDir}/.prepared`) && pathExists(`${packageDir}/bootstrap.cjs`) &&
          pathExists(`${packageDir}/node_modules/@deepseek-ai/dsh/lib/bin.js`);
        hilog.info(0x0D51, 'PTKernel', 'version=%{public}s id=%{public}s cache=%{public}s',
          kernel.version, kernel.hash.slice(0, 12), ready ? 'hit' : 'extract');
        if (!ready) {
          if (kernel.hash !== DSH_SHA256) throw new Error('导入内核失效，重新打开将恢复内置版本');
          const staging = `${dataDir}/.runtime-staging`;
          if (pathExists(staging)) await fs.rmdir(staging);
          const archive = fs.openSync(archiveFile, fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.WRITE_ONLY);
          try {
            const buffer = new ArrayBuffer(1024 * 1024);
            fs.lseek(source.fd, source.offset, fs.WhenceType.SEEK_SET);
            let copied = 0;
            while (copied < source.length) {
              const read = await fs.read(source.fd, buffer, {
                length: Math.min(buffer.byteLength, source.length - copied)
              });
              if (read <= 0 || await fs.write(archive.fd, buffer, { length: read }) !== read) {
                throw new Error('写入内核资源失败。');
              }
              copied += read;
            }
          } finally {
            fs.closeSync(archive);
          }
          fs.mkdirSync(staging);
          await zlib.decompressFile(archiveFile, staging);
          if (!pathExists(`${staging}/bootstrap.cjs`) || !pathExists(`${staging}/node_modules/@deepseek-ai/dsh/lib/bin.js`)) {
            throw new Error('本机内核资源不完整');
          }
          const marker = fs.openSync(`${staging}/.prepared`, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY);
          fs.closeSync(marker);
          if (pathExists(packageDir)) await fs.rmdir(packageDir);
          fs.renameSync(staging, packageDir);
        }
      } finally {
        context.resourceManager.closeRawFdSync(ARCHIVE);
        if (pathExists(archiveFile)) fs.unlinkSync(archiveFile);
      }
      if (pathExists(startupFile)) fs.unlinkSync(startupFile);
      const shim = `${packageDir}/puretalk-node-shim.cjs`;
      const shimFile = fs.openSync(shim, fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.WRITE_ONLY);
      try {
        fs.writeSync(shimFile.fd, NODE_SHIM);
      } finally {
        fs.closeSync(shimFile);
      }
      const result = nativeEntry.startLocalDsh(shim, dataDir);
      if (result !== 1) throw new Error(`本机 Node.js 启动失败（${result}）。`);
    }

    const deadline = Date.now() + STARTUP_TIMEOUT_MS;
    while (Date.now() < deadline) {
      if (pathExists(startupFile)) {
        const result = JSON.parse(fs.readTextSync(startupFile)) as StartupResult;
        if (result.error) throw new Error(result.error);
        if (result.port && result.port > 0 && result.port < 65536 && result.token) {
          DshLocalHost.reportTransportStatus(dataDir);
          DshKernelImport.ready(dataDir);
          DshKernelImport.cleaning = DshLocalHost.retirePackages(dataDir);
          return { port: result.port, token: result.token };
        }
      }
      if (nativeEntry.localDshState() === 2) throw new Error('本机 DSH 在启动时退出。');
      await pause(250);
    }
    throw new Error('本机 DSH 启动超时。');
  }

  private static async retirePackages(dataDir: string): Promise<void> {
    // Only app-owned extracted packages. profile and workspace live outside these directories.
    try {
      const entries = await fs.listFile(dataDir);
      let retired = 0;
      for (const name of entries) {
        if (name === RUNTIME || name === 'runtime-' + DshKernelImport.running.hash ||
          !/^(runtime-[0-9a-f]{64}|0\.2\.2-rc\.5-[0-9]+)$/.test(name)) continue;
        const dir = dataDir + '/' + name;
        if (!(await fs.lstat(dir)).isDirectory() || !pathExists(dir + '/.prepared') ||
          !pathExists(dir + '/bootstrap.cjs') || !pathExists(dir + '/node_modules/@deepseek-ai/dsh/package.json')) continue;
        await fs.rmdir(dir);
        retired++;
      }
      hilog.info(0x0D51, 'PTKernel', 'retired=%{public}d', retired);
    } catch (_) {
      hilog.warn(0x0D51, 'PTKernel', 'Retirement deferred until next start');
    }
  }

  private static async reportTransportStatus(dataDir: string): Promise<void> {
    const file = `${dataDir}/transport-status.txt`;
    let previous = '';
    for (let attempt = 0; attempt < 12; attempt++) {
      await pause(1500);
      try {
        const status = fs.readTextSync(file);
        if (status !== previous) hilog.info(0x0D51, 'PureTalkDSH', '%{public}s', status);
        previous = status;
      } catch (_) {
        // The first event stream has not finished its handshake yet.
      }
    }
  }
}
