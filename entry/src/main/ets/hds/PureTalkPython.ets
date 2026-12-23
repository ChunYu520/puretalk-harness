import { webview } from '@kit.ArkWeb';
import { decodeBase64Std, encodeBase64Std, utf8Decode } from '../kuikly/native/DshBytes';
import { jsonString, parseObject } from '../kuikly/native/DshJson';

export interface PythonFile {
  name: string;
  size: number;
  data: string;
}

export function validateFiles(list: PythonFile[]): PythonFile[] {
  if (!Array.isArray(list) || list.length > 4) throw new Error('产物数量无效');
  let total = 0;
  const seen = new Set<string>();
  for (const f of list) {
    if (typeof f.name !== 'string' || !/^[a-zA-Z0-9_\u4e00-\u9fff-]{1,48}\.(csv|txt|json)$/.test(f.name) ||
      f.name.toLowerCase() === 'input.csv' || seen.has(f.name.toLowerCase()) || typeof f.data !== 'string' ||
      f.data.length > 349528 || !Number.isInteger(f.size) || f.size < 0) throw new Error('产物名称或格式无效');
    seen.add(f.name.toLowerCase());
    total += f.size;
    if (total > 262144) throw new Error('产物超出上限');
    const bytes = f.data ? decodeBase64Std(f.data) : new Uint8Array(0);
    if (bytes.length !== f.size || (f.data && encodeBase64Std(bytes) !== f.data)) throw new Error('产物数据无效');
    const text = utf8Decode(bytes);
    if (text.includes('\u0000')) throw new Error('不支持二进制文件');
    if (f.name.endsWith('.json')) JSON.parse(text);
  }
  return list;
}

export class PythonResult {
  status: string = '失败';
  log: string = '运行环境自检失败，未开放执行';
  files: PythonFile[] = [];
  visual: string = '';
  errorType: string = '';
}

// A malformed sibling must not discard valid files or block recovery of a saved card.
export function recoverFiles(list: PythonFile[], result: PythonResult): PythonFile[] {
  const accepted: PythonFile[] = [];
  if (Array.isArray(list) && list.length <= 4) {
    const seen = new Set<string>();
    let total = 0;
    for (const file of list) {
      try {
        validateFiles([file]);
        const normalized = file.name.toLowerCase();
        if (total + file.size > 262144 || seen.has(normalized)) continue;
        total += file.size;
        seen.add(normalized);
        accepted.push(file);
      } catch (_) { continue; }
    }
    if (accepted.length === list.length) return accepted;
  }
  result.log += '\n部分产物已跳过，请检查文件名、UTF-8 编码、JSON 格式与大小。';
  return accepted;
}

function cleanOutput(text: string): string {
  return text.split('\n').filter((line: string) => !line.startsWith('PT1 ')).join('\n').trim()
    .replace(/(bearer\s+|sk-|ghp_)[\w.-]+/gi, '[已隐藏]')
    .replace(/(api[_-]?key|password|token)\s*[:=]\s*[^\s,]+/gi, '$1=[已隐藏]');
}

export class PythonJob {
  report: (log: string) => void = () => {};
  key: string;
  code: string;
  csv: string;
  cancelled: boolean = false;
  complete: (value: PythonResult) => void;

  constructor(key: string, code: string, csv: string, complete: (value: PythonResult) => void) {
    this.key = key;
    this.code = code;
    this.csv = csv;
    this.complete = complete;
  }
}

// Only load trusted packaged assets. User source and input are base64 data for WASM.
@Component
export struct PureTalkPython {
  job: PythonJob = new PythonJob('', '', '', (_result: PythonResult) => {});
  release: () => void = () => {};
  private web: webview.WebviewController = new webview.WebviewController();
  private started: boolean = false;
  private finished: boolean = false;
  private watchdog: number = -1;
  private timer: number = -1;
  private lastOutput: string = '';

  aboutToAppear(): void {
    this.watchdog = setTimeout(() => this.finish(new PythonResult()), 22000);
  }

  aboutToDisappear(): void {
    this.finish(new PythonResult());
  }

  private finish(value: PythonResult): void {
    if (this.finished) return;
    this.finished = true;
    clearTimeout(this.timer);
    clearTimeout(this.watchdog);
    if (this.job.cancelled) {
      value.status = '已取消';
      value.log = [this.lastOutput, '本次运行已停止'].filter((line: string) => !!line).join('\n');
      value.files = [];
      value.visual = '';
    }
    this.job.complete(value);
    this.release();
  }

  private async request(): Promise<void> {
    if (this.started || this.finished) return;
    this.started = true;
    try {
      if (this.job.cancelled) {
        this.finish(new PythonResult());
        return;
      }
      if (!/^[a-zA-Z0-9+/]+=*$/.test(this.job.code) || !/^[a-zA-Z0-9+/]*=*$/.test(this.job.csv)) {
        this.finish(new PythonResult());
        return;
      }
      const ok = await this.web.runJavaScript("startPython('" + this.job.code + "','" + this.job.csv + "')");
      if (ok !== 'true') throw new Error('blocked');
      this.poll();
    } catch (_) { this.finish(new PythonResult()); }
  }

  private async poll(): Promise<void> {
    if (this.finished) return;
    const value = new PythonResult();
    try {
      if (this.job.cancelled) await this.web.runJavaScript('stopPython()');
      const encoded = (await this.web.runJavaScript('pollPythonLive()')).replace(/^"|"$/g, '');
      if (this.finished) return;
      if (!encoded || encoded.startsWith('~')) {
        if (encoded.length > 70000) throw new Error('invalid output');
        if (encoded.length > 1) {
          const log = cleanOutput(utf8Decode(decodeBase64Std(encoded.slice(1))));
          if (log && this.lastOutput !== log) {
            this.lastOutput = log;
            this.job.report(log);
          }
        }
        this.timer = setTimeout(() => { this.poll(); }, 120);
        return;
      }
      if (encoded === 'blocked' || encoded.length > 700000) throw new Error('blocked');
      const raw = parseObject(utf8Decode(decodeBase64Std(encoded)));
      const status = jsonString(raw, 'status');
      this.lastOutput = cleanOutput(jsonString(raw, 'log')) || this.lastOutput;
      if (status === 'timeout') {
        value.status = '已超时';
        value.log = [this.lastOutput, '超过 8 秒，执行已终止'].filter((line: string) => !!line).join('\n');
      } else if (status === 'ok' || status === 'error') {
        value.status = status === 'ok' ? '成功' : '失败';
        const log = jsonString(raw, 'reason') + '\n' + jsonString(raw, 'log');
        if (status === 'error') {
          const match = /(?:^|\n)([A-Za-z]{1,48}Error)(?:[:\n]|$)/.exec(log);
          value.errorType = match ? match[1] : 'RuntimeError';
          if (/^(Syntax|Indentation|Tab)Error$/.test(value.errorType)) value.status = '语法错误';
          if (value.errorType === 'MemoryError' || /超过/.test(jsonString(raw, 'reason'))) value.status = '资源超限';
        }
        const lines = log.split('\n');
        if (status === 'ok') {
          const index = lines.findIndex((line: string) => line.startsWith('PT1 '));
          if (index >= 0) value.visual = lines.splice(index, 1)[0].slice(4) || 'invalid';
        }
        value.log = cleanOutput(lines.join('\n')) ||
          (status === 'ok' ? '执行完成，无文字输出' : 'Python 异常退出');
        if (status === 'ok') value.files = recoverFiles(raw['files'] as PythonFile[], value);
      }
      this.finish(value);
    } catch (_) { this.finish(new PythonResult()); }
  }

  build() {
    Web({ src: $rawfile('python/host.html'), controller: this.web })
      .javaScriptAccess(true).fileAccess(false).blockNetwork(true).domStorageAccess(false)
      .databaseAccess(false).geolocationAccess(false).imageAccess(false)
      .onPageEnd(() => { this.request(); })
      .onRenderExited(() => { this.finish(new PythonResult()); })
      .width(1).height(1).opacity(0).hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
  }
}
