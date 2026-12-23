import { promptAction, SegmentButtonV2Items, TabSegmentButtonV2, uiMaterial } from '@kit.ArkUI';
import { fileIo } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { PureTalkTrash, TrashedConversation } from './PureTalkTrash';
import { PureTalkHdsHeader } from './PureTalkHdsHeader';
import { LocalDshEndpoint } from '../kuikly/native/DshLocalHost';
import { DshOhosContext } from '../kuikly/native/DshOhosContext';
import { PureTalkRenameDialog } from './PureTalkRenameDialog';
import { PureTalkLocalApi } from '../kuikly/native/PureTalkLocalApi';
import { asRecord, jsonBool, jsonNumber, jsonObject, jsonString, mapOf } from '../kuikly/native/DshJson';

interface SessionActionOption {
  key: string;
  label: string;
}

interface ConversationRow {
  id: string;
  title: string;
  running: boolean;
  archived: boolean;
  pinned: boolean;
  blank: boolean;
  cwd: string;
  updatedAt: number;
}

interface WorkspaceGroup {
  cwd: string;
  name: string;
  rows: ConversationRow[];
  updatedAt: number;
}

@Component
export struct PureTalkHdsSidebar {
  endpoint: LocalDshEndpoint = { port: 0, token: '' };
  @Prop @Watch('refresh') open: boolean = false;
  @Prop topInset: number = 0;
  @Prop selectedId: string = '';
  onClose: () => void = (): void => {};
  onNew: () => void = (): void => {};
  onOpenSettings: () => void = (): void => {};
  onSelect: (id: string) => void = (_id: string): void => {};
  @State private rows: ConversationRow[] = [];
  onChanged: (id: string) => void = (_id: string): void => {};
  @State private listMode: string = '会话';
  @State private busy: boolean = false;
  @State private renameId: string = '';
  @State private renameTitle: string = '';
  @State private trash: TrashedConversation[] = [];
  @State private filter: string = '';
  @State private status: string = '';
  @State private creating: boolean = false;
  @State private workspaceNames: Record<string, string> = {};
  @State private hiddenWorkspaces: string[] = [];
  private workspaceRenameCwd: string = '';
  @State private workspaceRenameTitle: string = '';
  private workspaceRenameDialog: CustomDialogController = new CustomDialogController({
    builder: PureTalkRenameDialog({
      title: '重命名工作区',
      initial: this.workspaceRenameTitle,
      onConfirm: (value: string): void => { this.commitWorkspaceRename(value); }
    }),
    autoCancel: true,
    alignment: DialogAlignment.Center,
    customStyle: true,
    width: '100%',
    height: '100%',
    backgroundColor: Color.Transparent,
    cornerRadius: 0,
    maskColor: '#66000000'
  });
  private renameDialog: CustomDialogController = new CustomDialogController({
    builder: PureTalkRenameDialog({
      title: '编辑会话名称',
      initial: this.renameTitle,
      onConfirm: (value: string): void => { this.commitRename(value); }
    }),
    autoCancel: true,
    alignment: DialogAlignment.Center,
    customStyle: true,
    width: '100%',
    height: '100%',
    backgroundColor: Color.Transparent,
    cornerRadius: 0,
    maskColor: '#66000000'
  });
  @State private sessionActions: SessionActionOption[] = [];
  @State private sessionActionTitle: string = '';
  @State private menuOpen: boolean = false;
  private actionRowId: string = '';

  aboutToAppear(): void {
    this.refresh();
  }

  private refresh(): void {
    if (this.open) this.load();
  }

  private async load(): Promise<void> {
    this.status = '正在读取会话';
    try {
      await this.loadWorkspaceMeta();
      const workspace = await PureTalkLocalApi.call(this.endpoint, 'workspace.list');
      const archived = (workspace['archivedSessionIds'] as string[]) ?? [];
      const pins = (workspace['pinnedSessionIds'] as string[]) ?? [];
      const snapshot = await PureTalkLocalApi.call(this.endpoint, 'session.list');
      const items = (snapshot['items'] as Object[]) ?? [];
      this.trash = await PureTalkTrash.read();
      const rows = items.map((entry: Object): ConversationRow => {
        const item = asRecord(entry);
        const projection = jsonObject(jsonObject(item, 'projections'), 'values');
        const id = jsonString(item, 'sessionId');
        const prior = this.rows.find((row: ConversationRow) => row.id === id);
        return { id: id, title: jsonString(projection, 'title', prior?.title ?? '新会话'),
          running: jsonBool(item, 'running'), archived: archived.includes(id), pinned: pins.includes(id),
          blank: jsonBool(item, 'blank'),
          cwd: jsonString(projection, 'workingDirectory', jsonString(item, 'cwd')),
          updatedAt: jsonNumber(item, 'updatedAt') };
      }).filter((row: ConversationRow) => row.id.length > 0);
      archived.forEach((id: string) => {
        if (!rows.some((row: ConversationRow) => row.id === id)) {
          const prior = this.rows.find((row: ConversationRow) => row.id === id);
          const trashed = this.trash.find((entry: TrashedConversation) => entry.id === id);
          rows.push({ id: id, title: prior?.title ?? trashed?.title ?? '已归档会话', running: false,
            archived: true, pinned: false, blank: false, cwd: prior?.cwd ?? '', updatedAt: prior?.updatedAt ?? 0 });
        }
      });
      this.rows = rows.sort((left: ConversationRow, right: ConversationRow): number =>
        (left.pinned ? pins.indexOf(left.id) : 10000) - (right.pinned ? pins.indexOf(right.id) : 10000));
      this.status = '';
    } catch (_) {
      this.status = '无法读取会话';
    }
  }

  private displayed(): ConversationRow[] {
    const term = this.filter.trim().toLowerCase();
    return this.rows.filter((row: ConversationRow) => {
      if (!row.title.toLowerCase().includes(term)) return false;
      const trashed = this.trash.some((entry: TrashedConversation) => entry.id === row.id);
      if (this.listMode === '最近删除') return trashed;
      return !trashed && row.archived === (this.listMode === '归档');
    });
  }

  private workspaceRoot(): string {
    return `${DshOhosContext.filesDir()}/local-dsh/workspace`;
  }

  private workspaceMetaPath(): string {
    return `${DshOhosContext.filesDir()}/local-dsh/workspace-meta.json`;
  }

  private async loadWorkspaceMeta(): Promise<void> {
    try {
      const path = this.workspaceMetaPath();
      const file = await fileIo.open(path, fileIo.OpenMode.READ_ONLY);
      const stat = await fileIo.stat(path);
      const buffer = new ArrayBuffer(stat.size);
      await fileIo.read(file.fd, buffer);
      await fileIo.close(file);
      const text = new util.TextDecoder('utf-8').decodeToString(new Uint8Array(buffer));
      const data = JSON.parse(text) as Record<string, Object>;
      const names = data['names'] as Record<string, string> | undefined;
      const hidden = data['hidden'] as string[] | undefined;
      if (names !== undefined) this.workspaceNames = names;
      if (hidden !== undefined) this.hiddenWorkspaces = hidden;
    } catch (_) {
      // No metadata yet.
    }
  }

  private async saveWorkspaceMeta(): Promise<void> {
    try {
      const payload = JSON.stringify({ names: this.workspaceNames, hidden: this.hiddenWorkspaces });
      const file = await fileIo.open(this.workspaceMetaPath(),
        fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
      await fileIo.write(file.fd, payload);
      await fileIo.close(file);
    } catch (_) {
      promptAction.showToast({ message: '无法保存工作区设置' });
    }
  }

  private workspaceLabel(cwd: string): string {
    const custom = this.workspaceNames[cwd];
    if (custom !== undefined && custom.length > 0) return custom;
    if (!cwd || cwd === this.workspaceRoot()) return '默认工作区';
    const parts = cwd.split('/').filter((part: string) => part.length > 0);
    return parts.length > 0 ? parts[parts.length - 1] : '工作区';
  }

  private async commitWorkspaceRename(value: string): Promise<void> {
    if (this.workspaceRenameCwd.length === 0) return;
    const names: Record<string, string> = {};
    Object.keys(this.workspaceNames).forEach((key: string) => {
      names[key] = this.workspaceNames[key];
    });
    names[this.workspaceRenameCwd] = value;
    this.workspaceNames = names;
    await this.saveWorkspaceMeta();
    await this.load();
    promptAction.showToast({ message: '工作区已重命名' });
  }

  private confirmDeleteWorkspace(group: WorkspaceGroup): void {
    this.getUIContext().showAlertDialog({
      title: '删除工作区',
      message: `从会话列表中移除「${group.name}」？工作区里的会话不会被删除。`,
      primaryButton: { value: '取消', action: (): void => {} },
      secondaryButton: {
        value: '删除',
        action: (): void => {
          this.hiddenWorkspaces = [...this.hiddenWorkspaces, group.cwd];
          this.saveWorkspaceMeta();
          promptAction.showToast({ message: '已移除工作区' });
        }
      }
    });
  }

  @Builder private workspaceMenu(group: WorkspaceGroup) {
    Menu() {
      MenuItem({ content: '重命名工作区' }).onClick((): void => {
        this.workspaceRenameCwd = group.cwd;
        this.workspaceRenameTitle = group.name;
        this.workspaceRenameDialog.open();
      })
      MenuItem({ content: '删除工作区' }).onClick((): void => {
        this.confirmDeleteWorkspace(group);
      })
    }
  }

  private displayedGroups(): WorkspaceGroup[] {
    const groups: WorkspaceGroup[] = [];
    this.displayed().forEach((row: ConversationRow) => {
      if (this.hiddenWorkspaces.includes(row.cwd)) return;
      let group = groups.find((entry: WorkspaceGroup) => entry.cwd === row.cwd);
      if (group === undefined) {
        group = { cwd: row.cwd, name: this.workspaceLabel(row.cwd), rows: [], updatedAt: 0 };
        groups.push(group);
      }
      group.rows.push(row);
      group.updatedAt = Math.max(group.updatedAt, row.updatedAt);
    });
    return groups.sort((left: WorkspaceGroup, right: WorkspaceGroup): number => right.updatedAt - left.updatedAt);
  }

  private currentSessionBlank(): boolean {
    return this.rows.some((row: ConversationRow) => row.id === this.selectedId && row.blank);
  }

  private async newSessionIn(cwd: string): Promise<void> {
    if (this.busy) return;
    if (this.currentSessionBlank()) {
      promptAction.showToast({ message: '已经在新对话中' });
      return;
    }
    this.busy = true;
    try {
      const created = await PureTalkLocalApi.call(this.endpoint, 'session.create',
        cwd.length > 0 ? mapOf(['cwd'], [cwd]) : mapOf([], []));
      const id = jsonString(created, 'sessionId');
      if (id.length === 0) throw new Error('empty session');
      this.onSelect(id);
      this.onChanged(id);
      await this.load();
    } catch (_) {
      promptAction.showToast({ message: '无法在该工作区新建会话' });
    } finally {
      this.busy = false;
    }
  }

  private async createWorkspace(): Promise<void> {
    if (this.creating) return;
    if (this.currentSessionBlank()) {
      promptAction.showToast({ message: '已经在新对话中' });
      return;
    }
    this.creating = true;
    try {
      let path = '';
      for (let index = 1; index <= 99 && path.length === 0; index++) {
        const candidate = `${this.workspaceRoot()}/工作区 ${index}`;
        try {
          await fileIo.mkdir(candidate);
          path = candidate;
        } catch (_) {
          // Exists already; try the next numbered workspace folder.
        }
      }
      if (path.length === 0) throw new Error('workspace folder');
      const created = await PureTalkLocalApi.call(this.endpoint, 'session.create', mapOf(['cwd'], [path]));
      const id = jsonString(created, 'sessionId');
      if (id.length > 0) {
        this.onSelect(id);
        this.onChanged(id);
      }
      await this.load();
    } catch (_) {
      promptAction.showToast({ message: '无法创建工作区' });
    } finally {
      this.creating = false;
    }
  }

  private confirmTrash(row: ConversationRow): void {
    if (this.busy) return;
    this.getUIContext().showAlertDialog({
      title: '删除会话',
      message: `将「${row.title}」移到最近删除。你可以在最近删除中恢复。`,
      primaryButton: { value: '取消', action: (): void => {} },
      secondaryButton: { value: '移到最近删除', action: (): void => { this.mutate(row, 'trash'); } }
    });
  }

  private async mutate(row: ConversationRow, action: string): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    const id = row.id;
    const args = mapOf(['sessionId'], [id]);
    try {
      if (action === 'trash') {
        if (!row.archived) await PureTalkLocalApi.call(this.endpoint, 'workspace.archiveSession', args);
        const entries = await PureTalkTrash.read();
        if (!entries.some((entry: TrashedConversation) => entry.id === id)) {
          await PureTalkTrash.write([...entries, { id: id, title: row.title, wasArchived: row.archived }]);
        }
      } else if (action === 'recover') {
        const entries = await PureTalkTrash.read();
        const entry = entries.find((candidate: TrashedConversation) => candidate.id === id);
        if (entry && !entry.wasArchived) await PureTalkLocalApi.call(this.endpoint, 'workspace.unarchiveSession', args);
        await PureTalkTrash.write(entries.filter((candidate: TrashedConversation) => candidate.id !== id));
      } else if (action === 'fork') {
        const created = await PureTalkLocalApi.call(this.endpoint, 'session.fork', args);
        await this.load();
        this.onChanged(jsonString(created, 'sessionId'));
        return;
      } else if (action === 'rename') {
        const title = this.renameTitle.trim();
        if (!title) return;
        await PureTalkLocalApi.call(this.endpoint, 'session.rename', mapOf(['sessionId', 'title'], [id, title]));
        this.renameId = '';
      } else {
        const method = action === 'archive' ? 'workspace.archiveSession' :
          action === 'restore' ? 'workspace.unarchiveSession' :
          row.pinned ? 'workspace.unpinSession' : 'workspace.pinSession';
        await PureTalkLocalApi.call(this.endpoint, method, args);
      }
      await this.load();
      this.onChanged('');
      promptAction.showToast({ message: action === 'trash' ? '已移到最近删除' :
        action === 'archive' ? '会话已归档' : '已保存' });
    } catch (error) {
      this.status = row.running && (action === 'archive' || action === 'trash') ?
        '请结束当前生成后再操作。' : '操作失败，请稍后重试。';
    } finally {
      this.busy = false;
    }
  }

  private async commitRename(value: string): Promise<void> {
    const id = this.renameId;
    if (id.length === 0 || this.busy) return;
    this.busy = true;
    try {
      await PureTalkLocalApi.call(this.endpoint, 'session.rename',
        mapOf(['sessionId', 'title'], [id, value]));
      this.renameId = '';
      await this.load();
      this.onChanged('');
      promptAction.showToast({ message: '已重命名' });
    } catch (_) {
      this.status = '重命名失败，请稍后重试。';
    } finally {
      this.busy = false;
    }
  }

  private openSessionActions(row: ConversationRow): void {
    this.actionRowId = row.id;
    this.sessionActionTitle = row.title;
    const actions: SessionActionOption[] = [];
    if (this.listMode === '最近删除') {
      actions.push({ key: 'recover', label: '恢复会话' });
    } else if (row.archived) {
      actions.push({ key: 'restore', label: '取消归档' });
      actions.push({ key: 'trash', label: '移到最近删除' });
    } else {
      actions.push({ key: 'rename', label: '重命名' });
      actions.push({ key: 'pin', label: row.pinned ? '取消置顶' : '置顶' });
      actions.push({ key: 'fork', label: '从最近完成轮次分支' });
      actions.push({ key: 'archive', label: '归档' });
      actions.push({ key: 'trash', label: '移到最近删除' });
    }
    this.sessionActions = actions;
    this.menuOpen = true;
  }

  private handleSessionAction(key: string): void {
    const row = this.rows.find((entry: ConversationRow) => entry.id === this.actionRowId);
    if (row === undefined) return;
    if (key === 'rename') {
      this.renameId = row.id;
      this.renameTitle = row.title;
      this.renameDialog.open();
      return;
    }
    if (key === 'trash') {
      this.confirmTrash(row);
      return;
    }
    this.mutate(row, key);
  }

  @Builder private actionRow(title: string, icon: Resource, action: () => void) {
    Row({ space: 12 }) {
      SymbolGlyph(icon).fontSize(22).fontColor([$r('app.color.puretalk_text')])
      Text(title).fontSize(16).fontWeight(FontWeight.Medium).fontColor($r('app.color.puretalk_text'))
    }
    .height(48)
    .width('100%')
    .padding({ left: 14, right: 14 })
    .borderRadius(15)
    .backgroundColor($r('app.color.puretalk_card'))
    .onClick(action)
  }

  @Builder private workspaceHeader(group: WorkspaceGroup) {
    ListItem() {
      Row({ space: 8 }) {
        SymbolGlyph($r('sys.symbol.folder')).fontSize(18).fontColor([$r('app.color.puretalk_secondary')])
        Text(group.name).fontSize(13).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.puretalk_secondary')).maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
        Text(`${group.rows.length}`).fontSize(12).fontColor($r('app.color.puretalk_secondary'))
        Button({ type: ButtonType.Circle }) {
          Text('⋯').fontSize(17).fontColor($r('app.color.puretalk_secondary'))
        }
        .width(32).height(32).backgroundColor(Color.Transparent)
        .accessibilityText(group.name + '工作区操作')
        .bindMenu(this.workspaceMenu(group), {
          systemMaterial: new uiMaterial.ImmersiveMaterial({ style: uiMaterial.ImmersiveStyle.THICK })
        })
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.plus')).fontSize(15).fontColor([$r('app.color.puretalk_secondary')])
        }
        .width(32).height(32).backgroundColor(Color.Transparent)
        .accessibilityText('在' + group.name + '中新建会话')
        .onClick((): void => { this.newSessionIn(group.cwd); })
      }
      .width('100%')
      .height(32)
      .padding({ left: 6, right: 2 })
    }
  }

  @Builder private sessionMenu() {
    Menu() {
      ForEach(this.sessionActions, (action: SessionActionOption, index: number) => {
        MenuItem({ content: action.label })
          .border({
            width: { bottom: index < this.sessionActions.length - 1 ? 0.5 : 0 },
            color: '#1AFFFFFF'
          })
          .onClick((): void => {
            this.menuOpen = false;
            this.handleSessionAction(action.key);
          })
      }, (action: SessionActionOption) => action.key)
    }
  }

  @Builder private sessionRow(row: ConversationRow) {
    ListItem() {
      Column() {
        Row({ space: 4 }) {
          Row({ space: 8 }) {
            SymbolGlyph(row.pinned ? $r('sys.symbol.pin') : $r('sys.symbol.doc_plaintext_and_pencil'))
              .fontSize(18).fontColor([$r('app.color.puretalk_secondary')])
            Text(row.title).fontSize(15).fontColor($r('app.color.puretalk_text')).maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
            if (row.running) Text('运行中').fontSize(12).fontColor($r('app.color.puretalk_secondary'))
          }
          .height(48).layoutWeight(1).padding({ left: 10 }).onClick((): void => {
            if (this.listMode !== '会话') return;
            this.onSelect(row.id);
          })
          Button({ type: ButtonType.Circle }) {
            Text('⋯').fontSize(19).fontColor($r('app.color.puretalk_secondary'))
          }
          .height(44).width(44).backgroundColor(Color.Transparent)
          .accessibilityText('会话操作 ' + row.title)
          .onClick((): void => { this.openSessionActions(row); })
          .bindMenu(this.menuOpen && this.actionRowId === row.id, this.sessionMenu(), {
            systemMaterial: new uiMaterial.ImmersiveMaterial({
              style: uiMaterial.ImmersiveStyle.THICK
            }),
            onDisappear: (): void => { this.menuOpen = false; }
          })
        }
        .borderRadius(13).width('100%')
        .backgroundColor(row.id === this.selectedId && this.listMode === '会话' ?
          $r('app.color.puretalk_selection') : Color.Transparent)
      }
    }
  }

  @Builder private newPill(label: string, icon: Resource, action: () => void) {
    Button({ type: ButtonType.Capsule, buttonStyle: ButtonStyleMode.NORMAL }) {
      Row({ space: 5 }) {
        SymbolGlyph(icon).fontSize(15).fontColor([$r('app.color.puretalk_text')])
        Text(label).fontSize(13).fontColor($r('app.color.puretalk_text'))
      }
    }
    .height(34)
    .padding({ left: 12, right: 12 })
    .backgroundColor($r('app.color.puretalk_glass'))
    .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK)
    .border({ width: 0.5, color: $r('app.color.puretalk_glass_edge') })
    .shadow({ radius: 8, color: '#14000000', offsetY: 2 })
    .systemMaterial(new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.ULTRA_THIN,
      interactive: true,
      lightEffect: {}
    }))
    .onClick(action)
  }

  build() {
    Column({ space: 10 }) {
      PureTalkHdsHeader({ title: '会话', onClose: this.onClose })
      Row({ space: 8 }) {
        this.newPill('新会话', $r('sys.symbol.plus'), (): void => { this.onNew(); })
        this.newPill('新建工作区', $r('sys.symbol.folder_badge_plus'),
          (): void => { this.createWorkspace(); })
      }.width('100%')
      Search({ value: this.filter, placeholder: '搜索会话' }).height(42)
        .onChange((value: string) => { this.filter = value; })
      Row({ space: 2 }) {
        TabSegmentButtonV2({
          items: new SegmentButtonV2Items([
            { text: '会话' },
            { text: '归档' },
            { text: '最近删除' }
          ]),
          selectedIndex: this.listMode === '归档' ? 1 : this.listMode === '最近删除' ? 2 : 0,
          $selectedIndex: (index: number): void => {
            this.listMode = index === 1 ? '归档' : index === 2 ? '最近删除' : '会话';
            this.renameId = '';
          },
          backgroundSystemMaterial: new uiMaterial.ImmersiveMaterial({
            style: uiMaterial.ImmersiveStyle.THIN,
            lightEffect: {}
          })
        })
          .width('100%')
      }.width('100%')
      List({ space: 6 }) {
        if (this.listMode === '会话') {
          ForEach(this.displayedGroups(), (group: WorkspaceGroup) => {
            this.workspaceHeader(group)
            ForEach(group.rows, (row: ConversationRow) => {
              this.sessionRow(row)
            }, (row: ConversationRow) => row.id + ':' + row.title + ':' + row.pinned + ':' + row.archived)
          }, (group: WorkspaceGroup) => group.cwd + ':' + group.rows.length)
        } else {
          ForEach(this.displayed(), (row: ConversationRow) => {
            this.sessionRow(row)
          }, (row: ConversationRow) => row.id + ':' + row.title + ':' + row.pinned + ':' + row.archived)
        }
        if (this.displayed().length === 0 && !this.status) {
          ListItem() { Text('暂无' + this.listMode).fontSize(13).fontColor($r('app.color.puretalk_secondary')).padding(12) }
        }
        if (this.status.length > 0) {
          ListItem() {
            Text(this.status).fontSize(13).fontColor($r('app.color.puretalk_secondary')).padding(12)
          }
        }
      }
      .width('100%')
      .layoutWeight(1)
      .edgeEffect(EdgeEffect.Spring)
      .scrollBar(BarState.Off)
      this.actionRow('设置', $r('sys.symbol.gearshape'), this.onOpenSettings)
    }
    .width('100%')
    .height('100%')
    .padding({ top: this.topInset + 10, left: 14, right: 14, bottom: 22 })
    .backgroundColor($r('app.color.puretalk_page_bg'))
  }
}
