import { HdsListItemCard, SuffixText } from '@kit.UIDesignKit';
import { LocalDshEndpoint } from '../kuikly/native/DshLocalHost';
import { PureTalkLocalApi } from '../kuikly/native/PureTalkLocalApi';
import { asRecord, jsonObject, jsonString, mapOf } from '../kuikly/native/DshJson';
import { PureTalkHdsHeader } from './PureTalkHdsHeader';

interface ModelRow {
  provider: string;
  providerLabel: string;
  id: string;
  label: string;
  efforts: ModelEffort[];
  defaultEffort: string;
}

interface ModelEffort {
  id: string;
  title: string;
}

interface ModelGroup {
  provider: string;
  label: string;
  models: ModelRow[];
}

/** HDS model picker page used by the home composer. */
@Component
export struct PureTalkModelPicker {
  endpoint: LocalDshEndpoint = { port: 0, token: '' };
  sessionId: string = '';
  onPicked: (label: string, provider: string, model: string) => void = (): void => {};
  onClose: () => void = (): void => {};
  onOpenProviders: () => void = (): void => {};
  @State private groups: ModelGroup[] = [];
  @State private busy: boolean = true;
  @State private selectedProvider: string = '';
  @State private selectedModel: string = '';
  @State private selectedEffort: string = '';
  @State private expanded: string = '';
  @State private error: string = '';

  aboutToAppear(): void {
    this.load();
  }

  private async load(): Promise<void> {
    this.busy = true;
    this.error = '';
    try {
      const catalog = await PureTalkLocalApi.call(this.endpoint, 'session.models',
        mapOf(['sessionId'], [this.sessionId]));
      const current = jsonObject(catalog, 'current');
      this.selectedProvider = jsonString(current, 'provider');
      this.selectedModel = jsonString(current, 'model');
      this.selectedEffort = jsonString(current, 'reasoningEffort');
      const groups: ModelGroup[] = [];
      ((catalog['groups'] as Object[]) ?? []).forEach((entry: Object) => {
        const group = asRecord(entry);
        const provider = jsonString(group, 'id');
        const rows: ModelRow[] = [];
        ((group['models'] as Object[]) ?? []).forEach((modelEntry: Object) => {
          const model = asRecord(modelEntry);
          const id = jsonString(model, 'id');
          const reasoning = jsonObject(model, 'reasoning');
          const efforts = ((reasoning['efforts'] as Object[]) ?? []).map((entry: Object): ModelEffort => {
            const effort = asRecord(entry);
            return { id: jsonString(effort, 'id'), title: jsonString(effort, 'name', jsonString(effort, 'id')) };
          }).filter((effort: ModelEffort) => effort.id.length > 0);
          rows.push({ provider: provider, providerLabel: jsonString(group, 'name', provider),
            id: id, label: jsonString(model, 'name', id), efforts: efforts,
            defaultEffort: jsonString(reasoning, 'defaultEffort') });
        });
        groups.push({ provider: provider, label: jsonString(group, 'name', provider), models: rows });
      });
      this.groups = groups;
    } catch (_) {
      this.error = '无法读取模型列表，请稍后重试。';
    } finally {
      this.busy = false;
    }
  }

  private async pick(row: ModelRow, effort: string = ''): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    this.error = '';
    try {
      const args = mapOf(['sessionId', 'provider', 'model'], [this.sessionId, row.provider, row.id]);
      if (effort) args['reasoningEffort'] = effort;
      await PureTalkLocalApi.call(this.endpoint, 'session.selectModel', args);
      this.onPicked(row.label, row.provider, row.id);
    } catch (_) {
      this.error = '无法切换模型，请稍后重试。';
      this.busy = false;
    }
  }

  @Builder private modelRow(row: ModelRow) {
    HdsListItemCard({
      textItem: {
        primaryText: { text: row.label },
        secondaryText: row.providerLabel.length > 0 ? { text: row.providerLabel } : undefined
      },
      suffixItem: new SuffixText({
        text: row.provider === this.selectedProvider && row.id === this.selectedModel ? '当前' : ''
      }),
      onClick: (): void => {
        if (row.efforts.length) this.expanded = this.expanded === row.provider + ':' + row.id ? '' : row.provider + ':' + row.id;
        else this.pick(row);
      }
    })
      .width('100%')
    if (this.expanded === row.provider + ':' + row.id) {
      Scroll() {
        Row({ space: 6 }) {
          Button('默认').fontSize(13).onClick((): void => { this.pick(row); })
          ForEach(row.efforts, (effort: ModelEffort) => {
            Button(effort.title).fontSize(13)
              .buttonStyle(row.provider === this.selectedProvider && row.id === this.selectedModel &&
                effort.id === (this.selectedEffort || row.defaultEffort) ? ButtonStyleMode.EMPHASIZED : ButtonStyleMode.NORMAL)
              .onClick((): void => { this.pick(row, effort.id); })
          }, (effort: ModelEffort) => effort.id)
        }
      }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%')
    }
  }

  build() {
    Column() {
      PureTalkHdsHeader({ title: '选择模型', onClose: this.onClose })

      if (this.error.length > 0) {
        Text(this.error).fontSize(14).fontColor($r('app.color.puretalk_secondary'))
          .width('100%').padding({ left: 20, right: 20, bottom: 8 })
      }
      if (this.busy) {
        LoadingProgress().width(26).height(26).margin({ top: 24 })
      }
      Scroll() {
        Column({ space: 8 }) {
          ForEach(this.groups, (group: ModelGroup) => {
            Text(group.label).fontSize(14).fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.puretalk_secondary'))
              .width('100%').padding({ left: 4, top: 6 })
            ForEach(group.models, (row: ModelRow) => {
              this.modelRow(row)
            }, (row: ModelRow) => row.provider + ':' + row.id)
          }, (group: ModelGroup) => group.provider)
          if (!this.busy && this.groups.length === 0 && this.error.length === 0) {
            Text('暂无可用模型').fontSize(14).fontColor($r('app.color.puretalk_secondary')).padding(24)
            Button('配置模型服务商').onClick(this.onOpenProviders)
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 24 })
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
    .padding({ top: 8 })
    .backgroundColor($r('app.color.puretalk_page_bg'))
  }
}
