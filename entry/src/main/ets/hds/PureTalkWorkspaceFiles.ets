import { HdsListItemCard, SuffixTextAndArrow } from '@kit.UIDesignKit';
import { LocalDshEndpoint } from '../kuikly/native/DshLocalHost';
import { PureTalkLocalApi } from '../kuikly/native/PureTalkLocalApi';
import { asRecord, jsonNumber, jsonString, mapOf } from '../kuikly/native/DshJson';

interface WorkspaceFile {
  name: string;
  path: string;
  bytes: number;
}

@Component
export struct PureTalkWorkspaceFiles {
  endpoint: LocalDshEndpoint = { port: 0, token: '' };
  sessionId: string = '';
  onOpen: (path: string) => void = (_path: string): void => {};
  @State private files: WorkspaceFile[] = [];
  @State private query: string = '';
  @State private status: string = '';
  @State private busy: boolean = false;

  aboutToAppear(): void { this.load(); }

  private async load(): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    this.status = '';
    try {
      const result = await PureTalkLocalApi.call(this.endpoint, 'artifact.list', mapOf(['sessionId'], [this.sessionId]));
      this.files = ((result['files'] as Object[]) ?? []).map((entry: Object): WorkspaceFile => {
        const file = asRecord(entry);
        return { name: jsonString(file, 'name'), path: jsonString(file, 'path'), bytes: jsonNumber(file, 'size') };
      });
    } catch (_) {
      this.status = '无法读取工作区文件';
    } finally {
      this.busy = false;
    }
  }

  private matches(): WorkspaceFile[] {
    const query = this.query.trim().toLowerCase();
    return this.files.filter((file: WorkspaceFile): boolean => file.path.toLowerCase().includes(query));
  }

  build() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Search({ value: this.query, placeholder: '搜索工作区文件' }).height(42).layoutWeight(1)
          .onChange((value: string): void => { this.query = value; })
        Button('刷新', { buttonStyle: ButtonStyleMode.TEXTUAL }).height(42).enabled(!this.busy)
          .onClick((): void => { this.load(); })
      }.width('100%')
      if (this.busy) LoadingProgress().width(24).height(24)
      if (!this.busy && (this.status || !this.matches().length)) {
        Text(this.status || (this.query ? '没有匹配的文件' : '工作区还没有文件'))
          .fontSize(14).fontColor($r('app.color.puretalk_secondary')).padding(12)
      }
      List({ space: 7 }) {
        ForEach(this.matches(), (file: WorkspaceFile) => {
          ListItem() {
            HdsListItemCard({
              textItem: { primaryText: { text: file.name },
                secondaryText: file.path !== file.name ? { text: file.path } : undefined },
              suffixItem: new SuffixTextAndArrow({ text: file.bytes < 1024 ? `${file.bytes} B` :
                `${(file.bytes / 1024).toFixed(1)} KB` }),
              onClick: (): void => { this.onOpen(file.path); }
            }).width('100%')
          }
        }, (file: WorkspaceFile) => file.path)
      }.width('100%').layoutWeight(1)
    }.width('100%').height('100%').padding({ top: 8, left: 14, right: 14 })
  }
}
