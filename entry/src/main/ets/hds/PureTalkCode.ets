import { picker, fileIo as fs } from '@kit.CoreFileKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';
import { promptAction } from '@kit.ArkUI';
import { DshOhosContext, pathExists } from '../kuikly/native/DshOhosContext';
import { jsonString, mapOf } from '../kuikly/native/DshJson';
import { bytesToHex, decodeBase64Std, encodeBase64Std, utf8Decode, utf8Encode } from '../kuikly/native/DshBytes';
import { PythonJob, PythonResult, validateFiles, recoverFiles } from './PureTalkPython';
import { saveConversationFile } from './PureTalkArtifactViewer';

interface CsvInput {
  id: string;
  name: string;
  data: string;
}

class RecordData extends PythonResult {
  artifact?: string;
  run: string = '';
  owner: string = '';
  usedInput: string = '';
  history: string[] = [];
  revision: number = 1;
  source: string = '';
  constructor(source: string) {
    super();
    this.source = source;
    this.status = '待运行';
    this.log = '';
  }
}

async function selectCsv(): Promise<CsvInput | undefined> {
  const files = await new picker.DocumentViewPicker(DshOhosContext.require()).select({ maxSelectNumber: 1 });
  if (!files.length) return undefined;
  const name = decodeURIComponent(files[0].split('/').pop() || '');
  if (!/\.csv$/i.test(name)) throw new Error('请选择 CSV 文件');
  const file = await fs.open(files[0], fs.OpenMode.READ_ONLY);
  try {
    const length = (await fs.stat(file.fd)).size;
    if (length < 1 || length > 512 * 1024) throw new Error('请选择 512 KiB 以内的非空 CSV');
    const buf = new ArrayBuffer(length);
    if (await fs.read(file.fd, buf) !== length) throw new Error('读取 CSV 失败');
    const bytes = new Uint8Array(buf);
    try { utf8Decode(bytes); } catch (_) { throw new Error('请先将 CSV 转为 UTF-8'); }
    return { id: util.generateRandomUUID(), name: name.substring(0, 80), data: encodeBase64Std(bytes) };
  } finally { await fs.close(file); }
}

async function writeRecord(path: string, record: RecordData): Promise<void> {
  const tmp = path + '.tmp';
  const file = await fs.open(tmp, fs.OpenMode.WRITE_ONLY | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
  try {
    const data = utf8Encode(JSON.stringify(record));
    if (await fs.write(file.fd, data.buffer as ArrayBuffer) !== data.length) throw new Error('结果未完整保存');
  } finally { await fs.close(file); }
  fs.renameSync(tmp, path);
}

export class PureTalkCode {
  static repair?: (session: string, source: string, issue: string, done: (value: string) => void) => void;
  static show?: (action: string, source: string, done: (value: string) => void) => void;
  static execute?: (job: PythonJob) => void;
  static active?: PythonJob;
  private static inputs: Map<string, CsvInput> = new Map<string, CsvInput>();
  private static writes: Set<string> = new Set<string>();

  static reset(): void {
    PureTalkCode.inputs.clear();
    if (PureTalkCode.active) PureTalkCode.active.cancelled = true;
  }

  static async handle(data: Record<string, Object>, report: (log: string) => void = () => {}): Promise<Record<string, Object>> {
    const action = jsonString(data, 'action');
    const html = jsonString(data, 'language') === 'html';
    const original = jsonString(data, 'original');
    const session = jsonString(data, 'session');
    const id = jsonString(data, 'id');
    if (!session || !id || !original || original.length > 32768) throw new Error('消息标识缺失');
    const md = cryptoFramework.createMd('SHA256');
    await md.update({ data: utf8Encode(JSON.stringify([session, id, html ? 'html' : 'python', original])) });
    const key = bytesToHex((await md.digest()).data);
    const dir = DshOhosContext.require().filesDir + '/local-results';
    const path = dir + '/' + key + '.json';
    if (action === 'stop') {
      if (PureTalkCode.active?.key === key) PureTalkCode.active.cancelled = true;
      return {};
    }
    const mutating = ['edit','run','fix'].includes(action);
    if (mutating && PureTalkCode.writes.has(key)) throw new Error('正在处理');
    if (mutating) PureTalkCode.writes.add(key);
    try {
      return await PureTalkCode.perform(data, action, path, dir, key, html, original, report);
    } finally {
      if (mutating) PureTalkCode.writes.delete(key);
    }
  }

  private static async perform(data: Record<string, Object>, action: string, path: string, dir: string,
    key: string, html: boolean, original: string, report: (log: string) => void): Promise<Record<string, Object>> {
    let record = new RecordData(original);
    if (html) record.status = '静态预览 · 脚本已关闭';
    if (pathExists(path)) {
      try {
        record = JSON.parse(await fs.readText(path)) as RecordData;
        if (typeof record.source !== 'string' || !record.source.trim() || typeof record.log !== 'string' ||
          (record.owner && record.owner !== key) || (record.files && record.owner !== key)) {
          throw new Error('记录不匹配');
        }
        if (!record.files && record.artifact) {
          record.files = [{ name: 'summary.csv', size: decodeBase64Std(record.artifact).length, data: record.artifact }];
          record.run = 'legacy-' + key;
        }
        record.files = recoverFiles(record.files || [],record);
        record.history = Array.isArray(record.history) ? record.history : [];
        record.revision = record.revision || 1;
        record.artifact = undefined;
      } catch (_) {
        record = new RecordData(original);
        record.status = '历史结果不可用';
        record.log = '已恢复原始代码，请核对后再运行。';
      }
    }
    let preview = '';
    const input = PureTalkCode.inputs.get(key);
    let changed = false;
    try {
      if (action === 'pick') {
        if (!input && PureTalkCode.inputs.size >= 4) throw new Error('请先移除其他卡片的输入');
        const selected = await selectCsv();
        if (selected) PureTalkCode.inputs.set(key, selected);
      } else if (action === 'clear') {
        PureTalkCode.inputs.delete(key);
      } else if (action === 'edit' || action === 'preview' || action === 'fix') {
        const show = PureTalkCode.show;
        if (!show) throw new Error('编辑器不可用');
        let next = '';
        if (action === 'fix') {
          const repair = PureTalkCode.repair;
          if (!repair || html || !['失败','语法错误','已超时','资源超限'].includes(record.status) ||
            record.source !== jsonString(data, 'source') || record.run !== jsonString(data, 'run')) {
            throw new Error('请核对当前运行记录');
          }
          const allowed = ['SyntaxError','IndentationError','TabError','NameError','TypeError','IndexError',
            'KeyError','ValueError','FileNotFoundError','ModuleNotFoundError','ZeroDivisionError','MemoryError'];
          const type = record.status === '已超时' ? 'Timeout' : record.status === '资源超限' ? 'ResourceLimit' :
            allowed.includes(record.errorType) ? record.errorType : 'RuntimeError';
          const line = /File "<string>", line (\d{1,6})/.exec(record.log);
          const issue = type + (line ? ' @ ' + line[1] : '');
          next = await new Promise<string>(resolve => repair(jsonString(data,'session'),record.source,issue,resolve));
        } else {
          next = await new Promise<string>(resolve => show(action, record.source, resolve));
        }
        if (action !== 'preview' && next.trim() && next !== record.source) {
          if (utf8Encode(next).length > 32768) throw new Error('代码不能超过 32 KiB');
          const revised = new RecordData(next);
          revised.revision = record.revision + 1;
          revised.history = record.history.concat([(action === 'fix' ? 'AI 修正' : '手改') + ' → v' + revised.revision]).slice(-8);
          record = revised;
          record.status = html ? '已编辑' : '已编辑 · 请重新运行';
          changed = true;
        }
      } else if (action === 'run' && !html) {
        if (PureTalkCode.active) throw new Error('已有代码正在运行');
        if ((input?.id || '') !== jsonString(data, 'inputId')) throw new Error('输入已变化，请核对文件后重试');
        const execute = PureTalkCode.execute;
        if (!execute) throw new Error('运行环境不可用');
        if (record.source !== jsonString(data, 'source')) throw new Error('代码已更改，请核对后重试');
        const code = utf8Encode(record.source);
        if (code.length > 32768 || record.source.includes('\u0000')) throw new Error('代码无效或超过 32 KiB');
        const result = await new Promise<PythonResult>((resolve) => {
          const job = new PythonJob(key, encodeBase64Std(code), input?.data || '', resolve);
          job.report = (text: string) => {
            if (PureTalkCode.active === job && !job.cancelled) report(text);
          };
          PureTalkCode.active = job;
          execute(job);
        }).finally(() => { PureTalkCode.active = undefined; });
        record.status = result.status;
        record.log = (input ? '输入 · ' + input.name + '\n' : '') + result.log;
        record.run = util.generateRandomUUID();
        record.usedInput = input?.id || '';
        record.files = validateFiles(result.files);
        record.visual = result.visual;
        record.errorType = result.errorType;
        record.history = record.history.concat(['v' + record.revision + ' · ' + record.status]).slice(-8);
        changed = true;
      } else if (action === 'export' || action === 'view') {
        const name = jsonString(data, 'name');
        const file = record.files.find(f => f.name === name);
        if (!file || !record.run || record.run !== jsonString(data, 'run')) throw new Error('产物已变化，请刷新卡片');
        const bytes = file.data ? decodeBase64Std(file.data) : new Uint8Array(0);
        if (action === 'view') {
          const text = utf8Decode(bytes);
          preview = text.slice(0, 8192) + (text.length > 8192 ? '\n… 保存可查看全部内容' : '') || '空文件';
        } else if (await saveConversationFile(file.name, bytes)) promptAction.showToast({ message: '已保存到文件' });
      } else if (action === 'save') {
        const saved = await saveConversationFile(html ? 'page.html' : 'main.py', utf8Encode(record.source));
        if (saved) promptAction.showToast({ message: '已保存到文件' });
      }
      if (changed) {
        record.owner = key;
        if (!pathExists(dir)) fs.mkdirSync(dir, true);
        await writeRecord(path, record);
      }
    } catch (error) {
      const message = (error as Error).message;
      promptAction.showToast({ message: changed ? '结果未能持久保存，请检查空间' :
        (/^[\u4e00-\u9fff]/.test(message) ? message : '操作未完成，请重试') });
    }
    const selected = PureTalkCode.inputs.get(key);
    const changedInput = selected && record.run && record.usedInput !== selected.id;
    return mapOf(['status','log','files','source','input','inputId','run','preview','visual','history','revision'],
      [changedInput ? '已换输入 · 下方为上次结果' : record.status, record.log,
        record.files.map(f => f.name + ':' + f.size).join('|'), record.source,
        selected ? '只读 · ' + selected.name : '', selected?.id || '', record.run || '', preview,
        record.visual || '', record.history.join('  /  '), String(record.revision)]);
  }
}
