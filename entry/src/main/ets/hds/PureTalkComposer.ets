import { ComposerSkill } from './PureTalkUiHost';
import { DraftAttachment } from './PureTalkDraftAttachment';

export const PURETALK_INPUT_ID: string = 'puretalk-conversation-input';

/** One reasoning-effort choice of a model, shown as the model menu's level-2 list. */
export interface ComposerEffortOption {
  id: string;
  title: string;
}

/** One selectable model in the composer model menu. */
export interface ComposerModelOption {
  provider: string;
  providerLabel: string;
  id: string;
  label: string;
  imageInput: string;
  efforts: ComposerEffortOption[];
  current: boolean;
  /** The reasoning effort the session currently uses for this model, '' for the default. */
  currentEffort: string;
  /** First model of a provider group; the menu lists providers as headers. */
  groupStart: boolean;
}

/** One selectable Agent preset in the composer mode menu. */
export interface ComposerPresetOption {
  id: string;
  title: string;
  broken: string;
  current: boolean;
  isDefault: boolean;
}

@Component
export struct PureTalkComposer {
  @Link draft: string;
  @Prop model: string = '';
  @Prop mode: string = '';
  @Prop ready: boolean = false;
  @Prop stopping: boolean = false;
  @Prop generating: boolean = false;
  @Prop busySend: string = 'queue';
  @Prop submitting: boolean = false;
  @Prop attachment?: DraftAttachment = undefined;
  @Prop attachmentTarget: string = '';
  @Prop attachmentError: string = '';
  @Prop preparingAttachment: boolean = false;
  @Prop choosingAttachment: boolean = false;
  @Prop bottomInset: number = 0;
  @Prop skills: ComposerSkill[] = [];
  // Composer status readings: the same turns/steps, speed, token and context
  // figures the session projections report, shown under the input card.
  @Prop usageMode: string = 'detailed';
  @Prop usageTurns: number = 0;
  @Prop usageSteps: number = 0;
  @Prop usageTps: number = 0;
  @Prop usageTokens: string = '';
  @Prop usageCachePct: number = -1;
  @Prop usageContextPct: number = -1;
  // Composer model/mode menus. The chips open the native system Menu (HDS
  // material, motion, and level-2 submenus): the model card reads
  // "模型 <name>" and "推理等级 <effort>", each opening its own list.
  @Prop modelOptions: ComposerModelOption[] = [];
  @Prop presetOptions: ComposerPresetOption[] = [];
  @Prop menuBusy: boolean = false;
  @Prop menuHint: string = '';
  @Prop presetSelectable: boolean = false;
  @Prop currentModelName: string = '';
  @Prop currentEffortTitle: string = '';
  @Prop currentProvider: string = '';
  @Prop currentModelId: string = '';
  @Prop currentEfforts: ComposerEffortOption[] = [];
  onOpenModels: () => void = (): void => {};
  onOpenPresets: () => void = (): void => {};
  onPickModel: (provider: string, model: string, effort: string) => void =
    (_provider: string, _model: string, _effort: string): void => {};
  onPickPreset: (id: string, create: boolean) => void = (_id: string, _create: boolean): void => {};
  onSend: () => void = (): void => {};
  onStop: () => void = (): void => {};
  onPickAttachment: (photo: boolean) => void = (_photo: boolean): void => {};
  onRemoveAttachment: () => void = (): void => {};
  onPreviewAttachment: () => void = (): void => {};
  onCancelAttachment: () => void = (): void => {};
  onFocusChange: (focused: boolean) => void = (_focused: boolean): void => {};
  @State private focused: boolean = false;
  @State private showCommands: boolean = false;
  @State private railWidth: number = 0;
  @State private stripWidth: number = 0;
  private controller: TextAreaController = new TextAreaController();

  private matchingSkills(): ComposerSkill[] {
    if ((!this.draft.startsWith('/') && !this.showCommands) || /\s/.test(this.draft)) return [];
    const query = this.draft.startsWith('/') ? this.draft.slice(1).toLowerCase() : '';
    return this.skills.filter((skill: ComposerSkill): boolean => skill.name.toLowerCase().includes(query)).slice(0, 5);
  }

  private selectSkill(name: string): void {
    this.draft = `/${name} `;
    this.showCommands = false;
    this.getUIContext().getFocusController().requestFocus(PURETALK_INPUT_ID);
    this.controller.caretPosition(this.draft.length);
  }

  // Compact mode keeps one headline reading per group, like the web composer:
  // speed for the activity group and cache hit for the usage group. It also
  // takes over on narrow cards, where a detailed reading would be clipped.
  private compactReadings(): boolean {
    if (this.usageMode === 'compact') return true;
    return this.stripWidth > 0 && this.stripWidth < 336;
  }

  private activityReading(): string {
    const counts: string = (this.usageTurns > 0 || this.usageSteps > 0) ?
      `${this.usageTurns} 轮 ${this.usageSteps} 步` : '';
    const speed: string = this.usageTps > 0 ? `${this.usageTps} tok/s` : '';
    if (this.compactReadings()) return speed.length > 0 ? speed : counts;
    return counts.length > 0 && speed.length > 0 ? `${counts} · ${speed}` :
      (counts.length > 0 ? counts : speed);
  }

  private usageReading(): string {
    const cache: string = this.usageCachePct >= 0 ? `缓存命中 ${this.usageCachePct}%` : '';
    if (this.compactReadings()) return cache;
    return this.usageTokens.length > 0 && cache.length > 0 ?
      `${this.usageTokens} · ${cache}` : (this.usageTokens.length > 0 ? this.usageTokens : cache);
  }

  private stripCount(): number {
    let count = 0;
    if (this.activityReading().length > 0) count++;
    if (this.usageReading().length > 0) count++;
    if (this.usageContextPct >= 0) count++;
    return count;
  }

  private showsStrip(): boolean {
    return this.usageMode !== 'off' && this.stripCount() > 0;
  }

  @Builder private statsStrip() {
    Row() {
      if (this.activityReading().length > 0) {
        Row({ space: 5 }) {
          Image($r('app.media.usage_gauge')).width(12).height(12).objectFit(ImageFit.Contain).draggable(false)
          Text(this.activityReading()).fontSize(10.5).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            .fontColor($r('app.color.puretalk_secondary'))
        }
      }
      if (this.usageReading().length > 0) {
        Row({ space: 5 }) {
          Image($r('app.media.usage_database')).width(12).height(12).objectFit(ImageFit.Contain).draggable(false)
          Text(this.usageReading()).fontSize(10.5).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            .fontColor($r('app.color.puretalk_secondary'))
        }
      }
      if (this.usageContextPct >= 0) {
        Row({ space: 5 }) {
          Progress({ value: this.usageContextPct, total: 100, type: ProgressType.Ring })
            .width(12).height(12)
            .color($r('app.color.puretalk_secondary'))
            .backgroundColor($r('app.color.puretalk_outline'))
            .style({ strokeWidth: 2 })
          Text(`${this.usageContextPct}%`).fontSize(10.5).maxLines(1)
            .fontColor($r('app.color.puretalk_secondary'))
        }
      }
    }
    .width('100%')
    .padding({ left: 14, right: 14 })
    .alignItems(VerticalAlign.Center)
    .justifyContent(this.stripCount() > 1 ? FlexAlign.SpaceBetween : FlexAlign.Center)
    .onAreaChange((_oldArea: Area, area: Area): void => {
      const width = Number(area.width);
      if (Number.isFinite(width) && width > 0 && Math.abs(width - this.stripWidth) > 0.5) this.stripWidth = width;
    })
  }

  private modelHint(option: ComposerModelOption): string {
    const image = option.imageInput === 'supported' ? '图文' :
      option.imageInput === 'unsupported' ? '不接收图片' : '';
    const status = option.current ? '当前' : option.efforts.length > 0 ? `${option.efforts.length} 档推理` : '';
    return [status, image].filter((value: string): boolean => value.length > 0).join(' · ');
  }

  private presetHint(option: ComposerPresetOption): string {
    if (option.broken.length > 0) return '不可用';
    if (option.current) return '当前';
    if (option.isDefault) return '默认';
    return '';
  }

  private modelMenuMessage(): string {
    if (this.menuBusy) return '正在读取模型…';
    return this.menuHint.length > 0 ? this.menuHint : '当前会话没有可用模型';
  }

  private presetMenuMessage(): string {
    if (this.menuBusy) return '正在读取预设…';
    return this.menuHint.length > 0 ? this.menuHint : '当前内核没有可用的 Agent 预设';
  }

  // Level 1 of the model menu: the card the chip opens, mirroring the web
  // composer's "模型 / 推理等级" rows; each row carries a level-2 system menu.
  @Builder private modelCardMenu() {
    Menu() {
      MenuItem({
        content: '模型',
        labelInfo: this.currentModelName.length > 0 ? this.currentModelName : this.model,
        builder: this.modelListMenu
      })
      if (this.currentEfforts.length > 0) {
        MenuItem({
          content: '推理等级',
          labelInfo: this.currentEffortTitle.length > 0 ? this.currentEffortTitle : '默认',
          builder: this.effortListMenu
        })
      }
    }
  }

  @Builder private modelListMenu() {
    Menu() {
      if (this.modelOptions.length === 0) {
        MenuItem({ content: this.modelMenuMessage() }).enabled(false)
      }
      ForEach(this.modelOptions, (option: ComposerModelOption) => {
        MenuItem({ content: option.label, labelInfo: this.modelHint(option) })
          .selected(option.current)
          .onClick((): void => {
            this.onPickModel(option.provider, option.id, '');
          })
      }, (option: ComposerModelOption) => option.provider + ':' + option.id)
    }
  }

  @Builder private effortListMenu() {
    Menu() {
      MenuItem({ content: '默认', labelInfo: this.currentEffortTitle.length === 0 ? '当前' : '' })
        .onClick((): void => {
          this.onPickModel(this.currentProvider, this.currentModelId, '');
        })
      ForEach(this.currentEfforts, (effort: ComposerEffortOption) => {
        MenuItem({ content: effort.title, labelInfo: this.currentEffortTitle === effort.title ? '当前' : '' })
          .onClick((): void => {
            this.onPickModel(this.currentProvider, this.currentModelId, effort.id);
          })
      }, (effort: ComposerEffortOption) => effort.id)
    }
  }

  @Builder private presetMenu() {
    Menu() {
      if (this.presetOptions.length === 0) {
        MenuItem({ content: this.presetMenuMessage() }).enabled(false)
      }
      ForEach(this.presetOptions, (option: ComposerPresetOption) => {
        MenuItem({ content: option.title, labelInfo: this.presetHint(option) })
          .selected(option.current)
          .enabled(option.broken.length === 0)
          .onClick((): void => {
            this.onPickPreset(option.id, !this.presetSelectable);
          })
      }, (option: ComposerPresetOption) => option.id)
    }
  }

  @Builder private modelChip() {
    Button({ type: ButtonType.Capsule, buttonStyle: ButtonStyleMode.TEXTUAL }) {
      Row({ space: 4 }) {
        Text(this.model || '选择模型').fontSize(12).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.puretalk_text'))
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
        SymbolGlyph($r('sys.symbol.chevron_down')).fontSize(9)
          .fontColor([$r('app.color.puretalk_secondary')])
      }.width('100%').height(36).padding({ left: 10, right: 8 })
    }
    .height(36).padding(0)
    .layoutWeight(1)
    .constraintSize({ minWidth: 0, maxWidth: 172 })
    .backgroundColor($r('app.color.puretalk_control'))
    .accessibilityText('选择模型')
    .bindMenu(this.modelCardMenu)
  }

  @Builder private modeChip() {
    Button({ type: ButtonType.Capsule, buttonStyle: ButtonStyleMode.TEXTUAL }) {
      Row({ space: 4 }) {
        Text(this.railWidth < 345 ? '模式' : this.mode || 'Agent 预设').fontSize(12)
          .fontColor($r('app.color.puretalk_secondary'))
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
        SymbolGlyph($r('sys.symbol.chevron_down')).fontSize(9)
          .fontColor([$r('app.color.puretalk_secondary')])
      }.width('100%').height(36).padding({ left: 10, right: 8 })
    }
    .height(36).padding(0)
    .width(this.railWidth < 345 ? 60 : 90)
    .constraintSize({ minWidth: 0, maxWidth: 90 })
    .backgroundColor($r('app.color.puretalk_control'))
    .accessibilityText(this.mode ? 'Agent 预设，当前' + this.mode : 'Agent 预设')
    .bindMenu(this.presetMenu)
  }

  @Builder private attachmentMenu() {
    Menu() {
      MenuItem({ content: '从图库选图' }).onClick((): void => { this.onPickAttachment(true); })
      MenuItem({ content: '选择文件' }).onClick((): void => { this.onPickAttachment(false); })
    }
  }

  @Builder private attachmentPreview() {
    if (this.attachment) {
      Row({ space: 8 }) {
        if (this.attachment.mediaType) {
          Image('data:' + this.attachment.mediaType + ';base64,' + this.attachment.data)
            .width(34).height(34).borderRadius(8).objectFit(ImageFit.Cover).accessibilityText('待发送图片')
        } else {
          SymbolGlyph($r('sys.symbol.doc_plaintext_and_pencil')).fontSize(19)
            .fontColor([$r('app.color.puretalk_secondary')])
        }
        Column({ space: 2 }) {
          Text(this.attachment.name).fontSize(13).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            .fontColor($r('app.color.puretalk_text')).width('100%')
          Text(this.preparingAttachment ? '正在准备附件…' :
            this.attachmentError || (this.attachmentTarget ? '发送至 ' + this.attachmentTarget : '发送前请选择模型'))
            .fontSize(11).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
            .fontColor($r('app.color.puretalk_secondary')).width('100%')
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        if (this.preparingAttachment) {
          Button('取消', { buttonStyle: ButtonStyleMode.TEXTUAL }).height(40).onClick(this.onCancelAttachment)
        } else if (!this.submitting) {
          Button('预览', { buttonStyle: ButtonStyleMode.TEXTUAL }).height(40).onClick(this.onPreviewAttachment)
          Button({ type: ButtonType.Circle, buttonStyle: ButtonStyleMode.TEXTUAL }) {
            SymbolGlyph($r('sys.symbol.xmark')).fontSize(12).fontColor([$r('app.color.puretalk_secondary')])
          }.width(40).height(40).accessibilityText('移除待发附件').onClick(this.onRemoveAttachment)
        }
      }.margin({ left: 10, right: 10, top: 8 }).padding({ left: 8, right: 4, top: 3, bottom: 3 })
        .borderRadius(12).backgroundColor($r('app.color.puretalk_control'))
    }
  }

  build() {
    Column({ space: 6 }) {
      if ((this.focused || this.showCommands) && this.matchingSkills().length > 0) {
        Column() {
          ForEach(this.matchingSkills(), (skill: ComposerSkill) => {
            Button({ type: ButtonType.Normal, buttonStyle: ButtonStyleMode.TEXTUAL }) {
              Row({ space: 10 }) {
                Text('/' + skill.name).fontSize(13).fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.puretalk_text')).maxLines(1)
                Text(skill.description).fontSize(12).fontColor($r('app.color.puretalk_secondary'))
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
              }.width('100%').padding({ left: 14, right: 14 })
            }.width('100%').height(40).padding(0).onClick((): void => { this.selectSkill(skill.name); })
          }, (skill: ComposerSkill) => skill.name)
        }.width('100%').borderRadius(18).backgroundColor($r('app.color.puretalk_card'))
      }
      Column({ space: 4 }) {
        this.attachmentPreview()
        TextArea({ text: this.draft, placeholder: '发消息…', controller: this.controller })
          .id(PURETALK_INPUT_ID)
          .width('100%').constraintSize({ minHeight: 50, maxHeight: 122 })
          .backgroundColor(Color.Transparent).borderRadius(0)
          .padding({ left: 16, right: 16, top: 13, bottom: 4 })
          .fontSize(16).fontColor($r('app.color.puretalk_text'))
          .placeholderColor($r('app.color.puretalk_secondary'))
          .onChange((value: string): void => { this.draft = value; })
          .onFocus((): void => { this.focused = true; this.onFocusChange(true); })
          .onBlur((): void => { this.focused = false; this.showCommands = false; this.onFocusChange(false); })
        Row({ space: 7 }) {
          Row({ space: 6 }) {
          Button({ type: ButtonType.Circle, buttonStyle: ButtonStyleMode.TEXTUAL }) {
            SymbolGlyph($r('sys.symbol.paperclip')).fontSize(18).fontColor([$r('app.color.puretalk_secondary')])
          }.width(36).height(40).padding(0).enabled(!this.choosingAttachment)
            .accessibilityText('添加附件').bindMenu(this.attachmentMenu())
          if (this.skills.length > 0 && (this.draft.length === 0 || this.draft.startsWith('/'))) {
            Button('/', { type: ButtonType.Circle, buttonStyle: ButtonStyleMode.TEXTUAL })
              .fontSize(16).width(30).height(40).padding(0).accessibilityText('技能命令')
              .onClick((): void => {
                this.showCommands = !this.showCommands;
                if (this.showCommands && !this.draft.length) this.draft = '/';
                if (this.showCommands) this.getUIContext().getFocusController().requestFocus(PURETALK_INPUT_ID);
              })
          }
          this.modelChip()
          this.modeChip()
          }.layoutWeight(1).constraintSize({ minWidth: 0 })
          if (this.stopping) {
            Button({ type: ButtonType.Circle, buttonStyle: ButtonStyleMode.NORMAL }) {
              Rect().width(13).height(13).radius(2).fill(Color.White)
            }.width(42).height(42).padding(0).backgroundColor($r('app.color.puretalk_action'))
              .accessibilityText('停止生成').onClick(this.onStop)
          }
          if (!this.stopping || this.draft.trim().length > 0 || this.attachment !== undefined) {
            if (this.generating || this.stopping) {
              Button(this.busySend === 'steer' ? '插队' : '排队', { buttonStyle: ButtonStyleMode.NORMAL })
                .fontSize(12).height(42).padding({ left: 9, right: 9 })
                .enabled(this.ready && !this.submitting && (this.draft.trim().length > 0 || this.attachment !== undefined))
                .onClick(this.onSend)
            } else {
              Button({ type: ButtonType.Circle, buttonStyle: ButtonStyleMode.EMPHASIZED }) {
                SymbolGlyph($r('sys.symbol.arrow_up')).fontSize(22).fontColor([Color.White])
              }.width(42).height(42).padding(0).backgroundColor($r('app.color.puretalk_action'))
                .enabled(this.ready && !this.submitting && (this.draft.trim().length > 0 || this.attachment !== undefined))
                .accessibilityText('发送消息').onClick(this.onSend)
            }
          }
        }.width('100%').padding({ left: 8, right: 9, bottom: 8 })
          .onAreaChange((_oldArea: Area, area: Area): void => {
            this.railWidth = Number(area.width);
          })
      }.width('100%').borderRadius(22).backgroundColor($r('app.color.puretalk_card'))
        .border({ width: 1, color: this.focused ? $r('app.color.puretalk_action') : $r('app.color.puretalk_outline') })
      if (this.showsStrip()) {
        this.statsStrip()
      }
      Text('回答由AI生成，仅供参考')
        .width('100%').textAlign(TextAlign.Center)
        .fontSize(11).fontColor($r('app.color.puretalk_secondary'))
        .hitTestBehavior(HitTestMode.None)
    }.padding({ left: 12, right: 12, top: 4, bottom: this.focused ? 8 : Math.max(8, this.bottomInset) })
      .width('100%').constraintSize({ maxWidth: 760 })
  }
}
