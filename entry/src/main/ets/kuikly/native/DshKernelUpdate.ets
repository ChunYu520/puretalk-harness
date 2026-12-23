import { common } from '@kit.AbilityKit';
import { http } from '@kit.NetworkKit';
import { preferences } from '@kit.ArkData';
import fs from '@ohos.file.fs';
import { DshKernelImport } from './DshKernelImport';

const REPO = 'ChunYu520/PureTalk-Kernel';
const LIMIT = 300 * 1024 * 1024 + 512;

interface Asset {
  name: string;
  size: number;
  browser_download_url: string;
}

interface Release {
  draft: boolean;
  prerelease: boolean;
  tag_name: string;
  assets: Asset[];
}

export interface KernelUpdate {
  version: string;
  size: number;
}

function rank(version: string): number {
  const match = /^0\.3\.(0|[1-9]\d{0,4})(-rc\.(0|[1-9]\d{0,4}))?$/.exec(version);
  if (!match) return -1;
  return Number(match[1]) * 100001 + (match[2] ? Number(match[3]) : 100000);
}

function url(version: string): string {
  return 'https://github.com/' + REPO + '/releases/download/dsh-v' + version + '/PureTalk-' + version + '.ptk';
}

function latest(releases: Release[], current: string): KernelUpdate | undefined {
  let best = rank(current);
  if (best < 0) throw new Error('内核版本不在当前更新通道内');
  let update: KernelUpdate | undefined = undefined;
  for (const release of releases) {
    if (release.draft || !release.tag_name.startsWith('dsh-v')) continue;
    const version = release.tag_name.substring(5);
    if (rank(version) <= best || (!current.includes('-rc.') && (release.prerelease || version.includes('-rc.')))) continue;
    for (const asset of release.assets) {
      if (asset.browser_download_url === url(version) && asset.name === 'PureTalk-' + version + '.ptk' &&
        Number.isInteger(asset.size) && asset.size > 512 && asset.size <= LIMIT) {
        update = { version: version, size: asset.size };
        best = rank(version);
      }
    }
  }
  return update;
}

export class DshKernelUpdate {
  static async automatic(context: common.UIAbilityContext): Promise<boolean> {
    const store = await preferences.getPreferences(context, 'kernel_updates');
    return await store.get('automatic', false) === true;
  }

  static async setAutomatic(context: common.UIAbilityContext, enabled: boolean): Promise<void> {
    const store = await preferences.getPreferences(context, 'kernel_updates');
    await store.put('automatic', enabled);
    await store.flush();
  }

  static async daily(context: common.UIAbilityContext): Promise<KernelUpdate | undefined> {
    if (!await DshKernelUpdate.automatic(context) || DshKernelImport.pending) return undefined;
    const store = await preferences.getPreferences(context, 'kernel_updates');
    const last = Number(await store.get('lastCheck', 0));
    const now = Date.now();
    if (last <= now && now - last < 86400000) return undefined;
    await store.put('lastCheck', now);
    await store.flush();
    return await DshKernelUpdate.check();
  }

  static async check(): Promise<KernelUpdate | undefined> {
    try {
      return await DshKernelUpdate.lookup('https://raw.githubusercontent.com/' + REPO + '/main/releases.json');
    } catch (_) {
      return await DshKernelUpdate.lookup('https://api.github.com/repos/' + REPO + '/releases?per_page=30');
    }
  }

  private static async lookup(address: string): Promise<KernelUpdate | undefined> {
    const request = http.createHttp();
    try {
      const response = await request.request(address, {
        header: { 'User-Agent': 'PureTalk-Harness' },
        usingCache: false, connectTimeout: 10000, readTimeout: 15000, maxLimit: 2097152,
        expectDataType: http.HttpDataType.STRING
      });
      if (response.responseCode !== 200) throw new Error('GitHub HTTP ' + response.responseCode);
      return latest(JSON.parse(response.result as string) as Release[], DshKernelImport.running.version);
    } finally {
      request.destroy();
    }
  }

  static async download(context: common.UIAbilityContext, update: KernelUpdate, progress: (percent: number) => void): Promise<void> {
    const current = DshKernelImport.running.version;
    if (DshKernelImport.busy || DshKernelImport.pending || rank(current) < 0 || rank(update.version) <= rank(current) ||
      update.size <= 512 || update.size > LIMIT) throw new Error('内核状态已变化，请重新检查');
    const file = context.cacheDir + '/kernel-download.ptk';
    DshKernelImport.busy = true;
    try {
      await DshKernelImport.cleaning;
      await DshKernelUpdate.receive(file, update, progress);
      await DshKernelImport.install(context.filesDir + '/local-dsh', file, update.version);
    } finally {
      try { fs.unlinkSync(file); } catch (_) {}
      DshKernelImport.busy = false;
    }
  }

  private static async receive(file: string, update: KernelUpdate, progress: (percent: number) => void): Promise<void> {
    const req = http.createHttp();
    let sink: fs.File | undefined = undefined;
    let timer: number = -1;
    try {
      sink = await fs.open(file, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      const fd = sink.fd;
      let size = 0;
      let percent = -1;
      await new Promise<void>((resolve, reject) => {
        let ended = false;
        let ok = false;
        timer = setTimeout(() => reject(new Error('下载超时')), 300000);
        req.on('dataReceive', (bytes: ArrayBuffer) => {
          try {
            size += bytes.byteLength;
            if (size > update.size || fs.writeSync(fd, bytes) !== bytes.byteLength) {
              reject(new Error('内核文件写入失败'));
              return;
            }
            const next = Math.floor(size * 100 / update.size);
            if (next !== percent) {
              percent = next;
              progress(next);
            }
          } catch (_) { reject(new Error('内核文件写入失败，请检查空间')); }
        });
        req.on('dataEnd', () => {
          ended = true;
          if (ok) resolve();
        });
        req.requestInStream(url(update.version), {
          header: { 'User-Agent': 'PureTalk-Harness' }, usingCache: false, connectTimeout: 15000, readTimeout: 240000
        }).then((status: number) => {
          if (status !== 200) {
            reject(new Error('GitHub HTTP ' + status));
            return;
          }
          ok = true;
          if (ended) resolve();
        }).catch(() => reject(new Error('下载失败')));
      });
      if (size !== update.size) throw new Error('内核包下载不完整');
    } finally {
      clearTimeout(timer);
      req.off('dataReceive');
      req.off('dataEnd');
      req.destroy();
      if (sink) await fs.close(sink);
    }
  }
}
