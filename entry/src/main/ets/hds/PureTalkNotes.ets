import { preferences } from '@kit.ArkData';
import { systemShare } from '@kit.ShareKit';
import { HdsListItemCard, SuffixTextAndArrow } from '@kit.UIDesignKit';
import { util } from '@kit.ArkTS';
import { DshOhosContext } from '../kuikly/native/DshOhosContext';
import { saveConversationFile } from './PureTalkArtifactViewer';

interface ConversationNote {
  id: string;
  sessionId: string;
  sessionTitle: string;
  title: string;
  body: string;
  task?: string;
}

export class PureTalkNoteStore {
  private static store(): Promise<preferences.Preferences> {
    return preferences.getPreferences(DshOhosContext.require(), 'puretalk_conversation_notes');
  }

  static async list(): Promise<ConversationNote[]> {
    const store = await PureTalkNoteStore.store();
    return JSON.parse(String(await store.get('entries', '[]'))) as ConversationNote[];
  }

  static async save(notes: ConversationNote[]): Promise<void> {
    const store = await PureTalkNoteStore.store();
    await store.put('entries', JSON.stringify(notes));
    await store.flush();
  }

  static async add(sessionId: string, sessionTitle: string, body: string): Promise<boolean> {
    if (body.length > 12000) throw new Error('回复较长，请使用「另存回复」保存全文');
    const notes = await PureTalkNoteStore.list();
    if (notes.some((note: ConversationNote) => note.sessionId === sessionId && note.body === body)) return false;
    if (notes.length >= 30) throw new Error('已保存 30 条笔记，请先导出或删除旧笔记');
    const firstLine = body.trim().split('\n')[0].replace(/^#+\s*/, '').slice(0, 50);
    const note: ConversationNote = {
      id: util.generateRandomUUID(), sessionId: sessionId, sessionTitle: sessionTitle,
      title: firstLine || '会话笔记', body: body
    };
    await PureTalkNoteStore.save([note, ...notes]);
    return true;
  }
}

@Component
export struct PureTalkNotes {
  onBack: () => void = (): void => {};
  onSource: (sessionId: string) => void = (_id: string): void => {};
  @State private notes: ConversationNote[] = [];
  @State private selected: string = '';
  @State private title: string = '';
  @State private body: string = '';
  @State private status: string = '';
  @State private busy: boolean = false;
  @State private task: string = '';

  aboutToAppear(): void { this.load(); }

  private async load(): Promise<void> {
    try { this.notes = await PureTalkNoteStore.list(); } catch (_) { this.status = '无法读取笔记'; }
  }

  private edit(note: ConversationNote): void {
    this.selected = note.id;
    this.title = note.title;
    this.body = note.body;
    this.task = note.task ?? '';
    this.status = '';
  }

  private async update(remove: boolean = false): Promise<void> {
    if (this.busy || !this.selected || (!remove && (!this.title.trim() || !this.body.trim()))) return;
    this.busy = true;
    try {
      const notes = await PureTalkNoteStore.list();
      const next = remove ? notes.filter((row: ConversationNote) => row.id !== this.selected) :
        notes.map((row: ConversationNote): ConversationNote => row.id !== this.selected ? row :
          { id: row.id, sessionId: row.sessionId, sessionTitle: row.sessionTitle, title: this.title.trim(),
            body: this.body, task: this.task });
      await PureTalkNoteStore.save(next);
      this.notes = next;
      if (remove) this.selected = '';
      this.status = remove ? '已删除' : '已保存';
    } catch (_) { this.status = '无法保存笔记'; } finally { this.busy = false; }
  }

  private async export(): Promise<void> {
    try {
      if (await saveConversationFile(this.title.trim() + '.md', new util.TextEncoder().encodeInto(this.body))) {
        this.status = '已导出';
      }
    } catch (_) { this.status = '无法导出笔记'; }
  }

  private async share(): Promise<void> {
    if (!this.body.trim() || this.busy) return;
    this.busy = true;
    try {
      const data = new systemShare.SharedData({
        utd: 'general.plain-text', title: this.title.trim() || '会话笔记', content: this.body
      });
      await new systemShare.ShareController(data).show(DshOhosContext.require(), {
        selectionMode: systemShare.SelectionMode.SINGLE
      });
    } catch (_) {
      this.status = '无法打开系统分享，可使用 Markdown 导出';
    } finally {
      this.busy = false;
    }
  }

  private source(): ConversationNote | undefined {
    return this.notes.find((note: ConversationNote) => note.id === this.selected);
  }

  build() {
    Column({ space: 9 }) {
      Row({ space: 8 }) {
        Text(this.selected ? '编辑笔记' : '会话笔记').fontSize(21).fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.puretalk_text')).layoutWeight(1)
        Button('返回', { buttonStyle: ButtonStyleMode.TEXTUAL }).onClick((): void => {
          if (this.selected) { this.selected = ''; this.status = ''; } else this.onBack();
        })
      }.width('100%')
      if (this.selected) {
        TextInput({ text: this.title, placeholder: '笔记标题' }).maxLength(100)
          .onChange((value: string): void => { this.title = value; })
        TextArea({ text: this.body, placeholder: '笔记正文' }).maxLength(12000).layoutWeight(1)
          .onChange((value: string): void => { this.body = value; })
        Row({ space: 8 }) {
          Text('设为待办').fontSize(14).fontColor($r('app.color.puretalk_text')).layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.task.length > 0 })
            .onChange((enabled: boolean): void => { this.task = enabled ? 'open' : ''; })
          if (this.task) {
            Button(this.task === 'done' ? '已完成' : '标记完成', { buttonStyle: ButtonStyleMode.TEXTUAL })
              .onClick((): void => { this.task = this.task === 'done' ? 'open' : 'done'; })
          }
        }.width('100%')
        Flex({ wrap: FlexWrap.Wrap }) {
          Button('保存').margin(3).enabled(!this.busy && !!this.title.trim() && !!this.body.trim())
            .onClick((): void => { this.update(); })
          Button('导出 Markdown', { buttonStyle: ButtonStyleMode.NORMAL }).margin(3)
            .onClick((): void => { this.export(); })
          if (canIUse('SystemCapability.Collaboration.SystemShare')) {
            Button('分享笔记', { buttonStyle: ButtonStyleMode.TEXTUAL }).margin(3)
              .enabled(!this.busy && this.body.trim().length > 0)
              .onClick((): void => { this.share(); })
          }
          Button('打开来源会话', { buttonStyle: ButtonStyleMode.TEXTUAL }).margin(3).onClick((): void => {
            const id = this.source()?.sessionId;
            if (id) this.onSource(id);
          })
          Button('删除笔记', { buttonStyle: ButtonStyleMode.TEXTUAL }).margin(3).onClick((): void => {
            this.getUIContext().showAlertDialog({ title: '删除笔记', message: '将删除这份本地笔记及其待办状态。',
              primaryButton: { value: '取消', action: (): void => {} },
              secondaryButton: { value: '删除', action: (): void => { this.update(true); } } });
          })
        }.width('100%')
      } else {
        if (!this.notes.length) Text('可以从一条助手回复中保存笔记').fontSize(14)
          .fontColor($r('app.color.puretalk_secondary'))
        List({ space: 8 }) {
          ForEach(this.notes, (note: ConversationNote) => {
            ListItem() {
              HdsListItemCard({
                textItem: { primaryText: { text: note.title },
                  secondaryText: { text: note.sessionTitle || '来源会话' } },
                suffixItem: new SuffixTextAndArrow({ text: note.task === 'done' ? '已完成' :
                  note.task === 'open' ? '待办' : '' }),
                onClick: (): void => { this.edit(note); }
              }).width('100%')
            }
          }, (note: ConversationNote) => note.id + ':' + note.title + ':' + (note.task ?? ''))
        }.width('100%').layoutWeight(1)
      }
      if (this.status) Text(this.status).fontSize(13).fontColor($r('app.color.puretalk_secondary'))
    }.padding(16).width('100%').height('100%')
  }
}
