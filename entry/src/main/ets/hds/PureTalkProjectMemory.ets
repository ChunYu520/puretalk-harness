import { HdsListItemCard, SuffixText } from '@kit.UIDesignKit';
import { preferences } from '@kit.ArkData';
import { DshOhosContext } from '../kuikly/native/DshOhosContext';
import { LocalDshEndpoint } from '../kuikly/native/DshLocalHost';
import { PureTalkLocalApi } from '../kuikly/native/PureTalkLocalApi';
import { asRecord, jsonObject, jsonString, mapOf } from '../kuikly/native/DshJson';

export interface LocalProject {
  id: string;
  title: string;
  sessions: string[];
}

export interface ProjectReference {
  id: string;
  sessionId: string;
  title: string;
  savedAt: number;
  body: string;
}

export class PureTalkProjects {
  static async list(endpoint: LocalDshEndpoint): Promise<LocalProject[]> {
    const workspace = await PureTalkLocalApi.call(endpoint, 'workspace.list');
    return ((workspace['items'] as Object[]) ?? []).map((entry: Object): LocalProject => {
      const row = asRecord(entry);
      const id = jsonString(row, 'workspaceId');
      return { id: id, title: jsonString(row, 'title', '项目'), sessions: (row['sessionIds'] as string[]) ?? [] };
    }).filter((project: LocalProject) => project.id.length > 0);
  }

  private static store(): Promise<preferences.Preferences> {
    return preferences.getPreferences(DshOhosContext.require(), 'puretalk_project_references');
  }

  static async read(id: string): Promise<string> {
    if (!id) return '';
    return String(await (await PureTalkProjects.store()).get(id, ''));
  }

  static async write(id: string, note: string): Promise<void> {
    const store = await PureTalkProjects.store();
    await store.put(id, note.trim().slice(0, 1800));
    await store.flush();
  }

  static async references(id: string): Promise<ProjectReference[]> {
    if (!id) return [];
    const store = await PureTalkProjects.store();
    return JSON.parse(String(await store.get('references:' + id, '[]'))) as ProjectReference[];
  }

  private static async writeReferences(id: string, references: ProjectReference[]): Promise<void> {
    const store = await PureTalkProjects.store();
    await store.put('references:' + id, JSON.stringify(references));
    await store.flush();
  }

  static async remember(projectId: string, sessionId: string, messageId: string, title: string,
    body: string): Promise<void> {
    const current = await PureTalkProjects.references(projectId);
    if (current.some((item: ProjectReference) => item.sessionId === sessionId &&
        (item.id === messageId || item.body === body))) return;
    if (current.length >= 3) throw new Error('项目最多可固定三条回复，请先移除一条');
    const item: ProjectReference = { id: messageId, sessionId: sessionId, title: title.slice(0, 80),
      savedAt: Date.now(), body: body };
    await PureTalkProjects.writeReferences(projectId, [...current, item]);
  }

  static async forget(projectId: string, selected: ProjectReference): Promise<void> {
    const current = await PureTalkProjects.references(projectId);
    await PureTalkProjects.writeReferences(projectId, current.filter((row: ProjectReference): boolean =>
      row.id !== selected.id || row.sessionId !== selected.sessionId));
  }
}

@Component
export struct PureTalkProjectMemory {
  endpoint: LocalDshEndpoint = { port: 0, token: '' };
  sessionId: string = '';
  onOpenSession: (id: string) => void = (_id: string): void => {};
  @State private projects: LocalProject[] = [];
  @State private selected: string = '';
  @State private active: string = '';
  @State private title: string = '';
  @State private note: string = '';
  @State private references: ProjectReference[] = [];
  @State private status: string = '';
  @State private busy: boolean = false;

  aboutToAppear(): void { this.load(); }

  private async load(preferred: string = ''): Promise<void> {
    this.busy = true;
    this.status = '';
    try {
      this.projects = await PureTalkProjects.list(this.endpoint);
      this.active = this.projects.find((row: LocalProject) => row.sessions.includes(this.sessionId))?.id ?? '';
      this.selected = preferred || this.active || this.projects[0]?.id || '';
      this.note = await PureTalkProjects.read(this.selected);
      this.references = await PureTalkProjects.references(this.selected);
    } catch (_) {
      this.status = '无法读取项目';
    } finally {
      this.busy = false;
    }
  }

  private async select(id: string): Promise<void> {
    if (this.busy || id === this.selected) return;
    this.selected = id;
    this.note = '';
    this.references = [];
    this.busy = true;
    try {
      this.note = await PureTalkProjects.read(id);
      this.references = await PureTalkProjects.references(id);
    } catch (_) { this.status = '无法读取项目资料'; }
    finally { this.busy = false; }
  }

  private async createProject(): Promise<void> {
    if (this.busy || !this.title.trim()) return;
    this.busy = true;
    try {
      const result = await PureTalkLocalApi.call(this.endpoint, 'project.createLocal', mapOf(['title'], [this.title.trim()]));
      const row = jsonObject(result, 'workspace');
      this.title = '';
      await this.load(jsonString(row, 'workspaceId'));
    } catch (_) {
      this.status = '无法创建项目';
    } finally {
      this.busy = false;
    }
  }

  private async save(): Promise<void> {
    if (this.busy || !this.selected) return;
    this.busy = true;
    try {
      await PureTalkProjects.write(this.selected, this.note);
      this.status = this.note.trim() ? '已固定项目资料' : '已清空固定资料';
    } catch (_) {
      this.status = '无法保存项目资料';
    } finally {
      this.busy = false;
    }
  }

  private async newSession(project: string): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    try {
      const args: Record<string, Object> = {};
      if (project) args['workspaceId'] = project;
      const result = await PureTalkLocalApi.call(this.endpoint, 'session.create', args);
      const id = jsonString(result, 'sessionId');
      if (!id) throw new Error('会话创建失败');
      this.onOpenSession(id);
    } catch (_) {
      this.status = '无法创建会话';
    } finally {
      this.busy = false;
    }
  }

  private async forget(reference: ProjectReference): Promise<void> {
    if (!this.selected || this.busy) return;
    this.busy = true;
    try {
      await PureTalkProjects.forget(this.selected, reference);
      this.references = await PureTalkProjects.references(this.selected);
      this.status = '已取消固定，之后的新会话将不再引用这条资料';
    } catch (_) {
      this.status = '无法取消固定，请重试';
    } finally {
      this.busy = false;
    }
  }

  build() {
    Scroll() {
      Column({ space: 10 }) {
        Row({ space: 8 }) {
          TextInput({ text: this.title, placeholder: '新项目名称' }).maxLength(60)
            .layoutWeight(1).onChange((text: string): void => { this.title = text; })
          Button('创建项目').enabled(!this.busy && this.title.trim().length > 0)
            .onClick((): void => { this.createProject(); })
        }.width('100%')
        ForEach(this.projects, (project: LocalProject) => {
          HdsListItemCard({
            textItem: { primaryText: { text: project.title } },
            suffixItem: new SuffixText({ text: project.id === this.active ? '当前会话所属项目' :
              project.id === this.selected ? '正在编辑' : '' }),
            onClick: (): void => { this.select(project.id); }
          }).width('100%')
        }, (project: LocalProject) => project.id)
        if (this.selected) {
          Text('固定资料会在该项目的新会话中随第一条消息发送。')
            .fontSize(13).fontColor($r('app.color.puretalk_secondary')).width('100%')
          TextArea({ text: this.note, placeholder: '输入希望在新会话中引用的决定、偏好或资料' })
            .height(125).maxLength(1800).onChange((value: string): void => { this.note = value; })
          ForEach(this.references, (item: ProjectReference) => {
            Column({ space: 6 }) {
              Text(item.title || '来源会话').fontSize(14).fontWeight(FontWeight.Medium).width('100%')
              Text(new Date(item.savedAt).toLocaleDateString()).fontSize(12).width('100%')
              Text(item.body).fontSize(14).maxLines(4).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
              Button('别再用这条', { buttonStyle: ButtonStyleMode.TEXTUAL }).enabled(!this.busy)
                .onClick((): void => { this.forget(item); })
            }.width('100%').padding(12).backgroundColor($r('app.color.puretalk_card')).borderRadius(12)
          }, (item: ProjectReference): string => item.sessionId + ':' + item.id)
          Flex({ wrap: FlexWrap.Wrap }) {
            Button('保存资料').enabled(!this.busy).margin(3).onClick((): void => { this.save(); })
            Button('项目内新会话', { buttonStyle: ButtonStyleMode.NORMAL }).enabled(!this.busy).margin(3)
              .onClick((): void => { this.newSession(this.selected); })
          }.width('100%')
        }
        Button('新建独立对话 · 不引用旧对话', { buttonStyle: ButtonStyleMode.TEXTUAL }).enabled(!this.busy)
          .onClick((): void => { this.newSession(''); })
        if (this.busy) LoadingProgress().width(25).height(25)
        if (this.status) Text(this.status).fontSize(13).fontColor($r('app.color.puretalk_secondary'))
      }.width('100%').padding(16)
    }.width('100%').height('100%')
  }
}
