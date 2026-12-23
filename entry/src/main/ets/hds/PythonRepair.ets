import { LocalDshEndpoint } from '../kuikly/native/DshLocalHost';
import { PureTalkLocalApi } from '../kuikly/native/PureTalkLocalApi';
import { mapOf, jsonString } from '../kuikly/native/DshJson';

export class RepairDraft {
  session: string = '';
  source: string = '';
  issue: string = '';
}

export function lineDiff(before: string, after: string): string {
  const a = before.split('\n');
  const b = after.split('\n');
  let start = 0;
  while (start < a.length && a[start] === b[start]) start++;
  let end = 0;
  while (end < a.length - start && end < b.length - start &&
    a[a.length - 1 - end] === b[b.length - 1 - end]) end++;
  const oldLines = a.slice(start, a.length - end);
  const newLines = b.slice(start, b.length - end);
  const rows: string[] = ['从第 ' + String(start + 1) + ' 行开始'];
  for (const line of oldLines) rows.push('− ' + line);
  for (const line of newLines) rows.push('+ ' + line);
  return rows.join('\n');
}

@Component
export struct PythonRepair {
  endpoint: LocalDshEndpoint = { port: 0, token: '' };
  draft: RepairDraft = new RepairDraft();
  done: (value: string) => void = () => {};
  @State private prompt: string = '';
  @State private destination: string = '';
  @State private busy: boolean = false;
  @State private message: string = '';
  @State private replacement: string = '';
  @State private diff: string = '';
  private revision: string = '';
  private closed: boolean = false;

  aboutToAppear(): void { this.request(false); }
  aboutToDisappear(): void { this.closed = true; }

  private async request(approve: boolean): Promise<void> {
    if (this.busy || this.closed || (approve && !this.revision)) return;
    this.busy = true;
    this.message = approve ? '已确认发送，等待修正版…' : '正在本机准备预览…';
    try {
      const args = mapOf(['sessionId','source','issue'], [this.draft.session, this.draft.source, this.draft.issue]);
      if (approve) args['approval'] = this.revision;
      const response = await PureTalkLocalApi.call(this.endpoint, 'code.repair', args);
      if (this.closed) return;
      const status = jsonString(response,'status');
      if (!approve && status === 'preview') {
        this.revision = jsonString(response,'revision');
        this.destination = jsonString(response,'provider') + ' · ' + jsonString(response,'model') + '\n' +
          jsonString(response,'target');
        this.prompt = jsonString(response,'prompt');
        this.message = '只发送以下文本。请检查代码中的敏感信息，选中的 CSV、日志及聊天记录不会附带。';
      } else if (approve && status === 'ok') {
        const source = jsonString(response,'source');
        if (!source.trim() || source === this.draft.source) {
          this.message = '没有可应用的修改，可返回手动编辑';
          return;
        }
        this.replacement = source;
        this.diff = lineDiff(this.draft.source, source);
        this.message = '− 删除  /  + 新增。应用后仍需手动运行。';
      } else {
        if (status === 'changed') this.revision = '';
        this.message = status === 'changed' ? '配置已变更，本次未发送。请关闭后重新预览。' :
          status === 'unsupported' ? '当前服务商不支持独立修正，请使用已配置的 HTTPS API' :
          '未取得有效修正版，请核对密钥、模型和网络，或手动编辑';
      }
    } catch (_) {
      if (!this.closed) this.message = '修正服务不可用，请检查当前内核和网络';
    } finally { this.busy = false; }
  }

  build() {
    Column({ space: 10 }) {
      Row() {
        Text(this.replacement ? '对比修正版' : '确认修正请求').fontSize(20)
          .fontColor($r('app.color.puretalk_text')).layoutWeight(1)
        Button(this.replacement ? '保留原版' : '关闭', { buttonStyle: ButtonStyleMode.TEXTUAL })
          .onClick(() => { this.closed = true; this.done(''); })
      }.width('100%')
      Text(this.destination).width('100%').fontSize(13).fontColor($r('app.color.puretalk_secondary'))
      Text(this.message).width('100%').fontSize(14).fontColor($r('app.color.puretalk_text'))
      Scroll() {
        Text(this.replacement ? this.diff + '\n\n完整修正版\n' + this.replacement : this.prompt)
          .fontFamily('monospace').fontSize(14).width('100%').padding(12)
          .fontColor($r('app.color.puretalk_text')).textSelectable(TextSelectableMode.SELECTABLE_UNFOCUSABLE)
      }.width('100%').layoutWeight(1).align(Alignment.TopStart)
        .backgroundColor($r('app.color.puretalk_card')).borderRadius(16)
      if (this.replacement) {
        Button('应用到原卡片').width('100%').onClick(() => { this.done(this.replacement); })
      } else {
        Button('确认发送').width('100%').enabled(!this.busy && this.revision.length > 0)
          .onClick(() => { this.request(true); })
      }
    }.width('100%').height('100%').padding(16)
  }
}
