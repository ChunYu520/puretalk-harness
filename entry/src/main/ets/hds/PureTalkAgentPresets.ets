import { HdsListItemCard, SuffixText } from '@kit.UIDesignKit';
import { LocalDshEndpoint } from '../kuikly/native/DshLocalHost';
import { PureTalkLocalApi } from '../kuikly/native/PureTalkLocalApi';
import { asRecord, jsonBool, jsonString } from '../kuikly/native/DshJson';
import { PureTalkHdsHeader } from './PureTalkHdsHeader';

export function presetLabel(id: string): string {
  switch (id) {
    case 'standard': return '标准模式';
    case 'ptc': return 'PTC 模式';
    case 'minimal': return '极简模式';
    case 'cordis': return '创造模式';
    default: return id;
  }
}

interface PresetRow {
  id: string;
  title: string;
  description: string;
  broken: string;
  isDefault: boolean;
}

@Component
export struct PureTalkAgentPresets {
  endpoint: LocalDshEndpoint = { port: 0, token: '' };
  @Prop currentPreset: string = '';
  @Prop canSelect: boolean = false;
  @Prop newSession: boolean = false;
  onPick: (id: string, create: boolean) => Promise<void> = (_id: string, _create: boolean) => Promise.resolve();
  onClose: () => void = (): void => {};
  @State private rows: PresetRow[] = [];
  @State private status: string = '';
  @State private busy: boolean = false;

  aboutToAppear(): void {
    this.load();
  }

  private async load(): Promise<void> {
    this.status = '正在读取预设';
    try {
      const roster = await PureTalkLocalApi.call(this.endpoint, 'agentPreset.list');
      this.rows = ((roster['presets'] as Object[]) ?? []).map((value: Object): PresetRow => {
        const row = asRecord(value);
        const id = jsonString(row, 'id');
        const description = id === 'standard' ? '日常对话、文件处理和手机内核支持的工具。' :
          id === 'minimal' ? '使用精简的 Agent 配置。手机端保留图像读取与上下文压缩。' :
          id === 'ptc' ? '加载 PTC 预设。桌面端的批量调用执行器在手机内核中停用。' :
          id === 'cordis' ? '加载创造模式预设。插件开发和桌面扩展能力受手机内核限制。' :
          jsonString(row, 'description');
        return { id: id, title: id === presetLabel(id) ? jsonString(row, 'name', id) : presetLabel(id),
          description: description, broken: jsonString(row, 'broken'), isDefault: jsonBool(row, 'isDefault') };
      });
      this.status = this.rows.length > 0 ? '' : '当前内核没有可用的 Agent 预设';
    } catch (_) {
      this.status = '无法读取预设，请重试';
    }
  }

  private async pick(row: PresetRow): Promise<void> {
    if (this.busy || row.broken || (!this.newSession && !this.canSelect)) return;
    this.busy = true;
    try {
      await this.onPick(row.id, this.newSession);
    } catch (_) {
      this.status = '无法应用预设，请确认会话仍未开始';
    } finally {
      this.busy = false;
    }
  }

  build() {
    Column({ space: 12 }) {
      PureTalkHdsHeader({ title: 'Agent 预设', onClose: this.onClose })
      if (!this.newSession && !this.canSelect) {
        Button('用预设新建').fontSize(13).onClick((): void => { this.newSession = true; })
      }
      Text(this.newSession ? '选择预设并创建会话' :
        this.canSelect ? '选择当前会话的工具和工作方式' : '此会话已开始，预设已锁定')
        .fontSize(14).fontColor($r('app.color.puretalk_secondary')).width('100%')
      if (this.status) {
        Text(this.status).fontSize(14).fontColor($r('app.color.puretalk_secondary')).width('100%')
      }
      Scroll() {
        Column({ space: 10 }) {
          ForEach(this.rows, (row: PresetRow) => {
            HdsListItemCard({
              textItem: {
                primaryText: { text: row.title },
                secondaryText: { text: row.broken || row.description }
              },
              suffixItem: new SuffixText({ text: row.broken ? '不可用' :
                !this.newSession && row.id === this.currentPreset ? '当前' : row.isDefault ? '默认' : '' }),
              onClick: (): void => { this.pick(row); }
            }).width('100%')
          }, (row: PresetRow) => row.id)
        }.width('100%')
      }.width('100%').layoutWeight(1).scrollBar(BarState.Off)
    }
    .padding({ top: 12, left: 16, right: 16, bottom: 16 })
    .width('100%').height('100%').backgroundColor($r('app.color.puretalk_page_bg'))
  }
}
