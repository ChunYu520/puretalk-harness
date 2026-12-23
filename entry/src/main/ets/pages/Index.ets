import { ErrorReason, KRRecord, Kuikly } from '@kuikly-open/render';
import router from '@ohos.router';
import hilog from '@ohos.hilog';
import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { privacyManager } from '@kit.AppGalleryKit';
import { KeyboardAvoidMode, LengthMetrics, promptAction, uiMaterial } from '@kit.ArkUI';
import { util } from '@kit.ArkTS';
import { BlurStrategy, DividerShowType, HdsNavigation, HdsNavigationTitleMode, HdsSideBar, HdsTabs,
  HdsListItemCard, ScrollEffectType, hdsMaterial } from '@kit.UIDesignKit';
import { KuiklyViewDelegate } from '../kuikly/KuiklyViewDelegate';
import globalNativeManager from '../kuikly/MyNativeManager';
import { DshOhosContext } from '../kuikly/native/DshOhosContext';
import { DshKernelUpdate } from '../kuikly/native/DshKernelUpdate';
import { DshRelayRuntime } from '../kuikly/native/DshRelayRuntime';
import { DshLocalHost, LocalDshEndpoint } from '../kuikly/native/DshLocalHost';
import { PureTalkShellBridge } from '../kuikly/native/PureTalkShellBridge';
import { PureTalkHdsSidebar } from '../hds/PureTalkHdsSidebar';
import { PureTalkHdsHeader } from '../hds/PureTalkHdsHeader';
import { PureTalkSettingsSheet } from '../hds/PureTalkSettingsSheet';
import { ProviderWelcome, needsProvider } from '../hds/ProviderWelcome';
import { PureTalkModelPicker } from '../hds/PureTalkModelPicker';
import { ConversationChrome, PureTalkUiHost } from '../hds/PureTalkUiHost';
import { PureTalkCode } from '../hds/PureTalkCode';
import { PythonRepair, RepairDraft } from '../hds/PythonRepair';
import { PureTalkPython, PythonJob } from '../hds/PureTalkPython';
import { StaticPage } from '../hds/StaticPage';
import { asRecord, jsonBool, jsonNumber, jsonObject, jsonString, mapOf } from '../kuikly/native/DshJson';
import { PureTalkLocalApi } from '../kuikly/native/PureTalkLocalApi';
import { PureTalkAgentPresets, presetLabel } from '../hds/PureTalkAgentPresets';
import { PureTalkTrajectory } from '../hds/PureTalkTrajectory';
import { PureTalkComposer, PURETALK_INPUT_ID, ComposerEffortOption, ComposerModelOption,
  ComposerPresetOption } from '../hds/PureTalkComposer';
import { ChatPreferences, defaultChatPreferences, PureTalkPreferences } from '../hds/PureTalkPreferences';
import { PureTalkArtifactViewer, saveConversationFile } from '../hds/PureTalkArtifactViewer';
import { PureTalkWorkspaceFiles } from '../hds/PureTalkWorkspaceFiles';
import { DraftAttachment, pickConversationAttachment } from '../hds/PureTalkDraftAttachment';
import { PureTalkStudyPhotos } from '../hds/PureTalkStudyPhotos';
import { PureTalkNotes, PureTalkNoteStore } from '../hds/PureTalkNotes';
import { LocalProject, ProjectReference, PureTalkProjectMemory, PureTalkProjects } from '../hds/PureTalkProjectMemory';

interface PendingPrompt {
  sessionId: string;
  originalId: string;
  requestId: string;
  text: string;
  file?: DraftAttachment;
  project: string;
  resume: boolean;
}

@Entry
@Component
struct Index {
  kuiklyViewDelegate = new KuiklyViewDelegate();
  pageName?: string;
  pageData?: KRRecord;
  @State exception?: string = "";
  @State localStartup: string = '';
  @State private welcomeProvider: boolean = false;
  @State private homeOpacity: number = 1;
  private nativeStack: NavPathStack = new NavPathStack();
  @State private nativeHds: boolean = false;
  @State private consentChecked: boolean = false;
  @State private consentGiven: boolean = false;
  @State private showSidebar: boolean = false;
  @State private replyMenuOpen: boolean = false;
  @State private allowRemember: boolean = false;
  @State private menuX: number = 80;
  @State private menuY: number = 120;
  private touchX: number = 80;
  private touchY: number = 120;
  private replySelection?: (action: string) => void;
  @State private showSettings: boolean = false;
  @State private settingsDetail: boolean = false;
  @State private closeDetailTick: number = 0;
  @State private viewportWidth: number = 0;
  @State private showConversationPanel: boolean = false;
  @State private panel: string = 'details';
  @State private pythonJob: PythonJob | undefined = undefined;
  @State private codeDraft: string = '';
  private codeDone?: (value: string) => void;
  private repairDraft: RepairDraft = new RepairDraft();
  private artifactLink: string = '';
  @State private artifactFromList: boolean = false;
  @State private detailsTab: number = 0;
  @State private composerText: string = '';
  @State private preferences: ChatPreferences = defaultChatPreferences();
  @State private sendingWhileBusy: boolean = false;
  @State private composerFocused: boolean = false;
  @State private contentBottom: number = 0;
  @State private chrome: ConversationChrome = {
    sessionId: '', model: '', ready: false, stopping: false, generating: false, welcome: false, demo: false, skills: []
  };
  private drafts: Map<string, string> = new Map<string, string>();
  private attachments: Map<string, DraftAttachment> = new Map<string, DraftAttachment>();
  private submittedAttachments: Map<string, string> = new Map<string, string>();
  private failedPrompts: Map<string, PendingPrompt> = new Map<string, PendingPrompt>();
  private latestPrompt: Map<string, string> = new Map<string, string>();
  private watches: Set<number> = new Set<number>();
  private pageClosed: boolean = false;
  private readonly switchedSessions: Set<string> = new Set<string>();
  private resolvePreview?: (accepted: boolean) => void;
  @State private previewDestination: string = '';
  @State private previewRows: string[] = [];
  @State private failedPrompt?: PendingPrompt = undefined;
  @State private attachment?: DraftAttachment = undefined;
  @State private attachmentError: string = '';
  @State private preparingAttachment: boolean = false;
  private attachmentSendRevision: number = 0;
  @State private studyPhoto?: DraftAttachment = undefined;
  private savingNote: boolean = false;
  private rememberingReply: boolean = false;
  @State private choosingAttachment: boolean = false;
  @State private sessionId: string = '';
  @State private conversationTitle: string = '';
  @State private activePreset: string = '';
  @State private sessionBlank: boolean = false;
  @State private usage: string = '';
  @State private usageSummary: string = '';
  @State private usageTurns: number = 0;
  @State private usageSteps: number = 0;
  @State private usageTps: number = 0;
  @State private usageTokens: string = '';
  @State private usageCachePct: number = -1;
  @State private usageContextPct: number = -1;
  // Composer model/mode menus: loaded per session so opening a chip can show
  // the current model, its reasoning effort and the preset list immediately.
  @State private modelOptions: ComposerModelOption[] = [];
  @State private presetOptions: ComposerPresetOption[] = [];
  @State private menuBusy: boolean = false;
  @State private menuHint: string = '';
  @State private currentModelName: string = '';
  @State private currentEffortTitle: string = '';
  @State private currentProvider: string = '';
  @State private currentModelId: string = '';
  @State private currentEfforts: ComposerEffortOption[] = [];
  @State private catalogSessionId: string = '';
  @State private permission: string = '';
  @State private traceRevision: number = 0;
  private refreshTimer: number = -1;
  private projectionRequest: number = 0;
  @StorageProp('puretalk_status_px') private statusPixels: number = 0;
  @StorageProp('puretalk_navigation_px') private navigationPixels: number = 0;
  @StorageProp('puretalk_keyboard_top_px') private keyboardTopPixels: number = 0;
  private modelPickerSessionId: string = '';
  private endpoint: LocalDshEndpoint = { port: 0, token: '' };

  private async ensureConsent(): Promise<void> {
    let results: privacyManager.AppPrivacyResult[] = [];
    try {
      results = privacyManager.getAppPrivacyResult();
    } catch (err) {
      console.warn(`privacy result unavailable: ${JSON.stringify(err)}`);
    }
    if (this.consentAgreed(results)) {
      this.consentGiven = true;
      this.consentChecked = true;
      return;
    }
    try {
      // Always ask the system service, even when the result query failed, so that
      // debug builds signed with the AGC app profile still show the official dialog.
      const consent = await privacyManager.requestAppPrivacyConsent(DshOhosContext.require());
      if (this.consentAgreed(consent.results)) {
        this.consentGiven = true;
        this.consentChecked = true;
      } else {
        DshOhosContext.require().terminateSelf();
      }
    } catch (err) {
      // The system privacy service is unavailable (e.g. the agreement is still a
      // draft in AppGallery Connect, or the build is not signed with the AGC app).
      console.warn(`privacy consent unavailable: ${JSON.stringify(err)}`);
      this.consentGiven = true;
      this.consentChecked = true;
    }
  }

  private consentAgreed(results: privacyManager.AppPrivacyResult[]): boolean {
    return results.length > 0 &&
      results.every((item: privacyManager.AppPrivacyResult): boolean =>
        item.result === privacyManager.AppPrivacyResultType.FULL_MODE_AGREED);
  }

  aboutToAppear() {
    this.pageClosed = false;
    const privacyReady = this.ensureConsent();
    AppStorage.setOrCreate<UIContext>("context", this.getUIContext());
    const context = getContext(this) as common.UIAbilityContext;
    DshOhosContext.attach(context);
    PureTalkCode.execute = (job: PythonJob) => { this.pythonJob = job; };
    PureTalkCode.repair = (session: string, source: string, issue: string, done: (value: string) => void) => {
      if (this.showConversationPanel || session !== this.chrome.sessionId) { done(''); return; }
      this.codeDone = done;
      this.repairDraft = new RepairDraft();
      this.repairDraft.session = session;
      this.repairDraft.source = source;
      this.repairDraft.issue = issue;
      this.openPanel('code-repair');
    };
    PureTalkCode.show = (action: string, source: string, done: (value: string) => void) => {
      if (this.showConversationPanel) { done(''); return; }
      this.codeDone = done;
      this.codeDraft = source;
      this.openPanel(action === 'edit' ? 'code-edit' : 'html-preview');
    };
    DshRelayRuntime.shared.attach();

    const params = router.getParams() as Record<string, Object>;
    this.pageName = params?.pageName as string;
    const incoming = ((params?.pageData as KRRecord) ?? {}) as Record<string, Object>;
    incoming['appId'] = 1;
    incoming['embeddedEngine'] = false;
    incoming['databaseDir'] = DshOhosContext.databaseDir();
    incoming['verboseDiagnostics'] = false;
    incoming['nativeDark'] = context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    incoming['nativeTitleBarHeight'] = 56 + this.getUIContext().px2vp(this.statusPixels);
    this.pageData = incoming as KRRecord;
    PureTalkUiHost.openModelPicker = (sessionId: string, _label: string): void => {
      this.modelPickerSessionId = sessionId;
      this.openPanel('model');
    };
    PureTalkUiHost.updateSession = (sessionId: string): void => { this.refreshSession(sessionId); };
    PureTalkUiHost.updateChrome = (state: ConversationChrome): void => {
      if (state.sessionId !== this.chrome.sessionId) {
        this.closeReplyMenu('');
        if (this.resolvePreview) this.finishPreview(false);
        this.failedPrompt = this.failedPrompts.get(state.sessionId);
        if (this.preparingAttachment) this.cancelAttachmentPreparation();
        this.attachmentError = '';
        if (this.chrome.sessionId && this.composerText) this.drafts.set(this.chrome.sessionId, this.composerText);
        if (this.chrome.sessionId && this.attachment) this.attachments.set(this.chrome.sessionId, this.attachment);
        this.composerText = this.drafts.get(state.sessionId) ?? (this.chrome.sessionId ? '' : this.composerText);
        this.drafts.delete(state.sessionId);
        this.attachment = this.attachments.get(state.sessionId);
        this.attachments.delete(state.sessionId);
      }
      this.chrome = state;
    };
    PureTalkUiHost.composerSent = (id: string, text: string): void => {
      if (id === this.chrome.sessionId && this.composerText === text) this.composerText = '';
      if (this.drafts.get(id) === text) this.drafts.delete(id);
      const submitted = this.submittedAttachments.get(id);
      if (submitted !== undefined) {
        if (this.chrome.sessionId === id && this.attachment?.id === submitted) this.attachment = undefined;
        if (this.attachments.get(id)?.id === submitted) this.attachments.delete(id);
        this.submittedAttachments.delete(id);
      }
    };
    PureTalkUiHost.preferencesChanged = (settings: ChatPreferences): void => {
      this.preferences = settings;
      PureTalkShellBridge.send('updateWorkSteps', settings.workSteps);
    };
    PureTalkUiHost.openConversationLink = (link: string): void => { this.openConversationLink(link); };
    PureTalkUiHost.exportReply = (content: string): void => { this.exportReply(content); };
    PureTalkUiHost.replyMenu = (canRemember: boolean, select: (action: string) => void): void => {
      this.closeReplyMenu('');
      this.allowRemember = canRemember;
      this.replySelection = select;
      this.menuX = Math.max(0, this.touchX - 10);
      this.menuY = Math.max(0, this.touchY - 10);
      this.replyMenuOpen = true;
    };
    PureTalkUiHost.prefillStudyPrompt = (content: string): void => {
      if (content && !this.composerText.includes(content)) {
        this.composerText = this.composerText.trim() ? this.composerText + '\n\n' + content : content;
      }
      this.getUIContext().getFocusController().requestFocus(PURETALK_INPUT_ID);
    };
    PureTalkUiHost.openStudyPhoto = (id: string): void => { this.showStudyPhoto(id); };
    PureTalkUiHost.prefillStudyPhoto = (sessionId: string, prompt: string, id: string): void => {
      this.prepareStudyReview(sessionId, prompt, id);
    };
    PureTalkUiHost.saveReplyNote = (sessionId: string, body: string): void => { this.saveReplyNote(sessionId, body); };
    PureTalkUiHost.rememberReply = (sessionId: string, messageId: string, body: string): void => {
      this.confirmRememberReply(sessionId, messageId, body);
    };
    if (!this.pageName) {
      this.localStartup = '正在启动 PureTalk Harness';
      DshLocalHost.start(context).then(async endpoint => {
        this.endpoint = endpoint;
        privacyReady.then(async () => {
          if (!this.consentGiven || this.pageClosed) return;
          const update = await DshKernelUpdate.daily(context);
          if (update && !this.pageClosed) {
            promptAction.showToast({ message: '发现内核 ' + update.version + '，请前往「设置 → 内核管理」更新' });
          }
        }).catch(() => {});
        try {
          this.preferences = await PureTalkPreferences.read();
          PureTalkPreferences.applyTheme(this.preferences.theme);
          incoming['nativeDark'] = this.preferences.theme === 'dark' ||
            (this.preferences.theme === 'system' && context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
        } catch (_) {
          this.preferences = defaultChatPreferences();
        }
        incoming['nativeWorkSteps'] = this.preferences.workSteps;
        this.nativeHds = canIUse('SystemCapability.UIDesign.HDSComponent.Full');
        if (this.nativeHds) this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE);
        incoming['connectionMode'] = 'local';
        incoming['embeddedEngine'] = true;
        incoming['nativeHdsShell'] = this.nativeHds;
        incoming['localDshPort'] = endpoint.port;
        incoming['localDshToken'] = endpoint.token;
        if (this.nativeHds) {
          await privacyReady;
          if (this.consentGiven) this.welcomeProvider = await needsProvider(endpoint).catch(() => false);
        }
        this.pageName = 'home';
        this.localStartup = '';
      }).catch((error: Error) => {
        hilog.error(0x0D51, 'PureTalkDSH', 'Startup failed: %{public}s', error.name);
        this.localStartup = '启动失败，请重新打开 PureTalk Harness';
      });
    }
  }

  aboutToDisappear(): void {
    PureTalkCode.reset();
    PureTalkCode.repair = undefined;
    PureTalkCode.execute = undefined;
    PureTalkCode.show = undefined;
    this.finishCode('');
    this.finishPreview(false);
    this.pageClosed = true;
    this.watches.forEach((timer: number) => { clearTimeout(timer); });
    this.watches.clear();
    PureTalkUiHost.openModelPicker = undefined;
    PureTalkUiHost.updateSession = undefined;
    PureTalkUiHost.updateChrome = undefined;
    PureTalkUiHost.composerSent = undefined;
    PureTalkUiHost.preferencesChanged = undefined;
    PureTalkUiHost.openConversationLink = undefined;
    PureTalkUiHost.exportReply = undefined;
    PureTalkUiHost.replyMenu = undefined;
    this.closeReplyMenu('');
    PureTalkUiHost.prefillStudyPrompt = undefined;
    PureTalkUiHost.openStudyPhoto = undefined;
    PureTalkUiHost.prefillStudyPhoto = undefined;
    PureTalkUiHost.saveReplyNote = undefined;
    PureTalkUiHost.rememberReply = undefined;
    clearTimeout(this.refreshTimer);
    this.projectionRequest++;
  }

  private async openConversationLink(raw: string): Promise<void> {
    const link = raw.trim();
    if (/^https?:\/\/[^\s]+$/i.test(link)) {
      try {
        await DshOhosContext.require().openLink(link, { appLinkingOnly: false });
      } catch (_) {
        promptAction.showToast({ message: '无法打开此网页链接' });
      }
    } else if (link && (!/^[\w+.-]+:/.test(link) || link.startsWith('sandbox:') || link.startsWith('file://'))) {
      this.artifactLink = link;
      this.artifactFromList = false;
      this.openPanel('file');
    } else {
      promptAction.showToast({ message: '此链接类型暂不支持' });
    }
  }

  private async exportReply(content: string): Promise<void> {
    try {
      const bytes = new util.TextEncoder().encodeInto(content);
      if (await saveConversationFile('PureTalk 回复.md', bytes)) {
        promptAction.showToast({ message: '回复已保存' });
      }
    } catch (_) {
      promptAction.showToast({ message: '回复保存失败，请重试' });
    }
  }

  private refreshSession(id: string): void {
    if (id !== this.sessionId) {
      this.sessionId = id;
      this.activePreset = '';
      this.conversationTitle = '';
      this.sessionBlank = false;
      this.usage = '';
      this.usageSummary = '';
      this.usageTurns = 0;
      this.usageSteps = 0;
      this.usageTps = 0;
      this.usageTokens = '';
      this.usageCachePct = -1;
      this.usageContextPct = -1;
      this.permission = '';
      this.projectionRequest++;
      this.modelOptions = [];
      this.presetOptions = [];
      this.menuHint = '';
      this.currentModelName = '';
      this.currentEffortTitle = '';
      this.currentProvider = '';
      this.currentModelId = '';
      this.currentEfforts = [];
      this.catalogSessionId = '';
      this.loadComposerMenus(id);
    }
    clearTimeout(this.refreshTimer);
    if (!id) return;
    this.refreshTimer = setTimeout((): void => { this.readProjections(id); }, 150);
  }

  private compactTokens(tokens: number): string {
    if (tokens >= 1000000) {
      const value = tokens / 1000000;
      return value >= 100 ? `${Math.round(value)}M` : `${value.toFixed(1).replace(/\.0$/, '')}M`;
    }
    if (tokens >= 1000) {
      const value = tokens / 1000;
      return value >= 100 ? `${Math.round(value)}K` : `${value.toFixed(1).replace(/\.0$/, '')}K`;
    }
    return String(tokens);
  }

  private async loadComposerMenus(id: string): Promise<void> {
    if (!id || this.endpoint.port <= 0) return;
    this.menuBusy = true;
    await this.loadModelCatalog(id);
    await this.loadPresetCatalog();
    if (id === this.sessionId) this.menuBusy = false;
  }

  private async loadModelCatalog(id: string): Promise<void> {
    if (!id || this.endpoint.port <= 0) return;
    try {
      const catalog = await PureTalkLocalApi.call(this.endpoint, 'session.models', mapOf(['sessionId'], [id]));
      const settings = await PureTalkLocalApi.call(this.endpoint, 'settings.describe')
        .catch((): Record<string, Object> => ({}));
      if (id !== this.sessionId) return;
      const configured = ((settings['namespaces'] as Object[]) ?? []).map(asRecord)
        .find((row: Record<string, Object>): boolean => jsonString(row, 'ns') === 'llm-pi-ai');
      const configuredProviders: Record<string, Object> = configured ?
        jsonObject(jsonObject(configured, 'value'), 'providers') : {};
      const current = jsonObject(catalog, 'current');
      const selectedProvider = jsonString(current, 'provider');
      const selectedModel = jsonString(current, 'model');
      const selectedEffort = jsonString(current, 'reasoningEffort');
      const options: ComposerModelOption[] = [];
      let currentName = '';
      let currentEffortTitle = '';
      let currentProvider = '';
      let currentModelId = '';
      let currentEfforts: ComposerEffortOption[] = [];
      ((catalog['groups'] as Object[]) ?? []).forEach((entry: Object) => {
        const group = asRecord(entry);
        const provider = jsonString(group, 'id');
        const providerLabel = jsonString(group, 'name', provider);
        const models = (group['models'] as Object[]) ?? [];
        models.forEach((modelEntry: Object, index: number) => {
          const model = asRecord(modelEntry);
          const modelId = jsonString(model, 'id');
          const label = jsonString(model, 'name', modelId);
          const providerSettings = jsonObject(configuredProviders, provider);
          const declaredModel = ((providerSettings['models'] as Object[]) ?? []).map(asRecord)
            .find((row: Record<string, Object>): boolean => jsonString(row, 'id') === modelId);
          const modalities = (model['inputModalities'] ?? declaredModel?.['input']) as string[] | undefined;
          const reasoning = jsonObject(model, 'reasoning');
          const efforts: ComposerEffortOption[] = ((reasoning['efforts'] as Object[]) ?? [])
            .map((effortEntry: Object): ComposerEffortOption => {
              const effort = asRecord(effortEntry);
              return { id: jsonString(effort, 'id'), title: jsonString(effort, 'name', jsonString(effort, 'id')) };
            }).filter((effort: ComposerEffortOption) => effort.id.length > 0);
          const isCurrent = provider === selectedProvider && modelId === selectedModel;
          if (isCurrent) {
            currentName = label;
            currentProvider = provider;
            currentModelId = modelId;
            currentEfforts = efforts;
            for (let i = 0; i < efforts.length; i++) {
              if (efforts[i].id === selectedEffort) currentEffortTitle = efforts[i].title;
            }
          }
          options.push({
            provider: provider, providerLabel: providerLabel, id: modelId, label: label,
            imageInput: Array.isArray(modalities) ? (modalities.includes('image') ? 'supported' : 'unsupported') : '',
            efforts: efforts, current: isCurrent, currentEffort: isCurrent ? selectedEffort : '',
            groupStart: index === 0
          });
        });
      });
      this.modelOptions = options;
      this.currentModelName = currentName;
      this.currentEffortTitle = currentEffortTitle.length > 0 ? currentEffortTitle : selectedEffort;
      this.currentProvider = currentProvider;
      this.currentModelId = currentModelId;
      this.currentEfforts = currentEfforts;
      this.catalogSessionId = id;
      this.menuHint = options.length > 0 ? '' : '当前会话没有可用模型';
    } catch (_) {
      if (id === this.sessionId) this.menuHint = '无法读取模型列表，请稍后重试';
    }
  }

  private async loadPresetCatalog(): Promise<void> {
    if (this.endpoint.port <= 0) return;
    try {
      const roster = await PureTalkLocalApi.call(this.endpoint, 'agentPreset.list');
      this.presetOptions = ((roster['presets'] as Object[]) ?? [])
        .map((value: Object): ComposerPresetOption => {
          const row = asRecord(value);
          const id = jsonString(row, 'id');
          return {
            id: id,
            title: id === presetLabel(id) ? jsonString(row, 'name', id) : presetLabel(id),
            broken: jsonString(row, 'broken'),
            current: id === this.activePreset,
            isDefault: jsonBool(row, 'isDefault')
          };
        });
    } catch (_) {
      if (this.presetOptions.length === 0) this.menuHint = '无法读取 Agent 预设，请稍后重试';
    }
  }

  private async pickComposerModel(provider: string, model: string, effort: string): Promise<void> {
    const id = this.sessionId;
    const previous = this.currentProvider;
    if (!id) return;
    try {
      const args = mapOf(['sessionId', 'provider', 'model'], [id, provider, model]);
      if (effort.length > 0) args['reasoningEffort'] = effort;
      await PureTalkLocalApi.call(this.endpoint, 'session.selectModel', args);
      if (previous && previous !== provider) this.switchedSessions.add(id);
      PureTalkShellBridge.send('modelSelected', '');
      await this.loadModelCatalog(id);
    } catch (_) {
      promptAction.showToast({ message: '切换模型失败，请稍后重试' });
    }
  }

  private requestModelSelection(provider: string, model: string, effort: string): void {
    if (this.sendingWhileBusy) return;
    if (this.chrome.generating && this.currentProvider !== provider) {
      promptAction.showToast({ message: '请在本轮结束后切换服务商' });
      return;
    }
    this.pickComposerModel(provider, model, effort);
  }

  private async readProjections(id: string): Promise<void> {
    const request = ++this.projectionRequest;
    try {
      const result = await PureTalkLocalApi.call(this.endpoint, 'session.projections', mapOf(['sessionId'], [id]));
      if (request !== this.projectionRequest || id !== this.sessionId) return;
      const values = jsonObject(result, 'values');
      this.conversationTitle = jsonString(values, 'title');
      this.activePreset = jsonString(values, 'agentPreset');
      this.sessionBlank = jsonBool(jsonObject(values, 'sessionListMetadata'), 'blank');
      this.permission = jsonString(jsonObject(values, 'permissions'), 'currentValue');
      const stats = jsonObject(values, 'sessionStats');
      const tokens = jsonObject(values, 'tokenUsage');
      const context = jsonObject(values, 'contextPressure');
      const turns = jsonNumber(stats, 'turns');
      const steps = jsonNumber(stats, 'steps');
      const decodeTime = jsonNumber(stats, 'decodeMs');
      const input = jsonNumber(tokens, 'uncachedInputTokens') + jsonNumber(tokens, 'cacheWriteTokens');
      const cached = jsonNumber(tokens, 'cacheReadTokens');
      const total = input + cached + jsonNumber(tokens, 'outputTokens');
      const capacity = jsonNumber(context, 'contextWindow');
      const pressure = jsonNumber(context, 'projectedTokens', jsonNumber(context, 'pressureTokens', -1));
      const fields: string[] = [];
      if (turns > 0 || steps > 0) fields.push(`${turns} 轮 ${steps} 步`);
      if (decodeTime > 0) fields.push(`${Math.round(jsonNumber(stats, 'decodeTokens') * 1000 / decodeTime)} tok/s`);
      if (total > 0) fields.push(`${this.compactTokens(total)} tok`);
      if (input + cached > 0) fields.push(`缓存命中 ${Math.round(cached * 100 / (input + cached))}%`);
      if (capacity > 0 && pressure >= 0) fields.push(`上下文 ${Math.round(pressure * 100 / capacity)}%`);
      this.usage = fields.join(' · ');
      this.usageTurns = turns;
      this.usageSteps = steps;
      this.usageTps = decodeTime > 0 ?
        Math.round(jsonNumber(stats, 'decodeTokens') * 1000 / decodeTime) : 0;
      this.usageTokens = total > 0 ? `${this.compactTokens(total)} tok` : '';
      this.usageCachePct = input + cached > 0 ? Math.round(cached * 100 / (input + cached)) : -1;
      this.usageContextPct = capacity > 0 && pressure >= 0 ? Math.round(pressure * 100 / capacity) : -1;
      this.usageSummary = [turns > 0 || steps > 0 ? `${turns} 轮 ${steps} 步` : '',
        total > 0 ? `${this.compactTokens(total)} tok` : ''].filter((value: string) => value.length > 0).join(' · ');
      this.traceRevision++;
    } catch (_) {
      if (request === this.projectionRequest) this.traceRevision++;
    }
  }

  private finishPreview(accepted: boolean): void {
    const resolve = this.resolvePreview;
    if (!resolve) return;
    this.resolvePreview = undefined;
    this.showConversationPanel = false;
    this.previewRows = [];
    resolve(accepted);
  }

  private async confirmContext(item: PendingPrompt): Promise<string | undefined> {
    const id = item.sessionId;
    const force = this.switchedSessions.has(id);
    const result = await PureTalkLocalApi.call(this.endpoint, 'session.preview', mapOf(['sessionId', 'force'], [id, force]));
    if (this.chrome.sessionId !== id || this.pageClosed) return undefined;
    if (result['required'] === false && !force) return '';
    const revision = jsonString(result, 'revision');
    const provider = jsonString(result, 'provider');
    if (!revision || !provider || !Array.isArray(result['history'])) throw new Error('无法核对会话');
    const name = this.modelOptions.find((row: ComposerModelOption) => row.provider === provider)?.providerLabel || provider;
    this.previewDestination = name + ' · ' + jsonString(result, 'model');
    const rows: string[] = [];
    const roles: Record<string, string> = { 'user': '用户', 'assistant': '助手', 'tool': '工具', 'developer': '上下文' };
    for (const entry of result['history'] as Object[]) {
      const row = asRecord(entry);
      rows.push((roles[jsonString(row, 'role')] || '上下文') + '\n' + jsonString(row, 'text'));
    }
    if (!rows.length) rows.push('本次没有历史消息');
    if (item.resume) {
      rows.push('继续上次失败的请求，复用历史中的原消息和附件。');
    } else {
      rows.push('本次消息\n' + (item.text.trim() || '仅附件'));
      if (item.project) rows.push(item.project);
      if (item.file) rows.push((item.file.mediaType ? '本次图片' : '本次文件引用') + '\n' +
        item.file.name + ' · ' + item.file.bytes + ' B');
    }
    this.previewRows = rows;
    this.preparingAttachment = false;
    const accepted = await new Promise<boolean>((resolve) => {
      this.resolvePreview = resolve;
      this.openPanel('confirm-context');
    });
    return accepted ? revision : undefined;
  }

  private retainFailedPrompt(item: PendingPrompt): void {
    const id = item.sessionId;
    if (this.latestPrompt.has(id) && this.latestPrompt.get(id) !== item.requestId) {
      this.logPrompt(item, 'stale');
      return;
    }
    this.failedPrompts.set(id, item);
    if (id === this.chrome.sessionId) {
      this.failedPrompt = item;
      if (!this.composerText && !this.attachment) {
        this.composerText = item.text;
        this.attachment = item.file;
      }
    } else if (!this.drafts.has(id) && !this.attachments.has(id)) {
      this.drafts.set(id, item.text);
      if (item.file) this.attachments.set(id, item.file);
    }
  }

  private logPrompt(item: PendingPrompt, state: string): void {
    hilog.info(0x0D51, 'PTRequest', 'id=%{public}s original=%{public}s state=%{public}s file=%{public}d',
      item.requestId.slice(0, 12), item.originalId.slice(0, 12), state, item.file ? 1 : 0);
  }

  private watchPrompt(item: PendingPrompt, misses: number = 0): void {
    if (misses === 0 && this.latestPrompt.get(item.sessionId) !== item.requestId) {
      this.latestPrompt.set(item.sessionId, item.requestId);
      this.logPrompt(item, item.resume ? 'resume' : 'sent');
    }
    if (this.pageClosed) return;
    const timer = setTimeout(async (): Promise<void> => {
      this.watches.delete(timer);
      try {
        const result = await PureTalkLocalApi.call(this.endpoint, 'session.history',
          mapOf(['sessionId', 'inspectRequest'], [item.sessionId, item.requestId]));
        const state = jsonString(result, 'state');
        if (this.pageClosed) return;
        if (state === 'done') {
          this.logPrompt(item, 'done');
          if (this.latestPrompt.get(item.sessionId) === item.requestId) {
            this.failedPrompts.delete(item.sessionId);
            if (this.chrome.sessionId === item.sessionId) this.failedPrompt = undefined;
          }
          return;
        }
        if (state === 'failed') {
          this.logPrompt(item, jsonBool(result, 'canResume') ? 'interrupted' : 'failed');
          this.retainFailedPrompt(item);
          return;
        }
        if (state === 'pending') {
          if (this.latestPrompt.get(item.sessionId) === item.requestId) this.watchPrompt(item);
          return;
        }
      } catch (_) {
        // A lost RPC reply does not tell us whether DSH accepted the message.
      }
      if (misses >= 5) {
        this.logPrompt(item, 'unconfirmed');
        this.retainFailedPrompt(item);
      }
      else this.watchPrompt(item, misses + 1);
    }, 1500);
    this.watches.add(timer);
  }

  private isOriginalDraft(item: PendingPrompt): boolean {
    return this.composerText === item.text && this.attachment?.id === item.file?.id;
  }

  private async sendComposer(retry?: PendingPrompt): Promise<void> {
    const id = this.chrome.sessionId;
    const failed = this.failedPrompt;
    if (!retry && failed && this.isOriginalDraft(failed)) retry = failed;
    if (retry && (id !== retry.sessionId || this.chrome.generating || this.chrome.stopping)) return;
    const text = retry ? retry.text : this.composerText;
    const attachment = retry ? retry.file : this.attachment;
    if (!id || !this.chrome.ready || (!text.trim() && !attachment) || this.sendingWhileBusy) return;
    if (attachment && !this.attachmentTarget()) {
      this.attachmentError = '请先选择接收附件的模型';
      return;
    }
    if (attachment?.mediaType && this.modelOptions.find((row: ComposerModelOption) => row.current)?.imageInput === 'unsupported') {
      this.attachmentError = '当前模型不接收图片，请选择图文模型';
      return;
    }
    this.getUIContext().getFocusController().clearFocus();
    this.sendingWhileBusy = true;
    this.attachmentError = '';
    this.preparingAttachment = attachment !== undefined;
    const revision = ++this.attachmentSendRevision;
    const mode = this.preferences.busySend === 'steer' ? 'steer' : 'queue';
    const requestId = retry?.requestId ?? util.generateRandomUUID();
    const item: PendingPrompt = { sessionId: id, text: text, file: attachment, requestId: requestId,
      originalId: retry?.originalId ?? requestId, project: retry?.project ?? '', resume: retry?.resume ?? false };
    let stage = 'history';
    try {
      if (retry) {
        const result = await PureTalkLocalApi.call(this.endpoint, 'session.history',
          mapOf(['sessionId', 'inspectRequest'], [id, retry.requestId]));
        const state = jsonString(result, 'state');
        if (state === 'failed') {
          if (!jsonBool(result, 'canResume')) {
            promptAction.showToast({ message: '内核无法续答这一轮，原草稿已保留，可修改后重新发送' });
            return;
          }
          item.resume = true;
          item.requestId = util.generateRandomUUID();
        } else if (state !== 'missing') {
          if (state === 'pending') this.watchPrompt(item);
          if (state === 'pending' || state === 'done') {
            this.failedPrompts.delete(id);
            if (this.chrome.sessionId === id) {
              this.failedPrompt = undefined;
              if (this.isOriginalDraft(item)) {
                this.composerText = '';
                this.attachment = undefined;
              }
            }
            promptAction.showToast({ message: state === 'done' ? '这条请求已完成' : '请求已接收，正在等待回复' });
          }
          return;
        }
      }
      stage = 'project';
      const projectContext = retry ? retry.project : this.sessionBlank ? (await this.projectContext(id)).slice(0, 3500) : '';
      item.project = projectContext;
      if (revision !== this.attachmentSendRevision || this.chrome.sessionId !== id) return;
      stage = 'preview';
      const previewRevision = await this.confirmContext(item);
      if (previewRevision === undefined || revision !== this.attachmentSendRevision || this.chrome.sessionId !== id) return;
      this.preparingAttachment = attachment !== undefined;
      stage = 'attachment';
      const part = attachment && !item.resume ? await this.prepareAttachment(id, attachment) : undefined;
      stage = 'send';
      if (revision !== this.attachmentSendRevision || this.chrome.sessionId !== id) return;
      this.preparingAttachment = false;
      if (retry) {
        this.failedPrompts.delete(id);
        this.failedPrompt = undefined;
      }
      if (attachment) this.submittedAttachments.set(id, attachment.id);
      if (!this.chrome.generating && !this.chrome.stopping) {
        const request = mapOf(['sessionId', 'text', 'requestId', 'originalId', 'resume'],
          [id, text, item.requestId, item.originalId, item.resume]);
        request['previewRevision'] = previewRevision;
        if (part) request['attachment'] = part;
        if (projectContext) request['projectContext'] = projectContext;
        PureTalkShellBridge.send('sendNativeDraft', JSON.stringify(request));
        this.switchedSessions.delete(id);
        this.watchPrompt(item);
        return;
      }
      if (retry) throw new Error('会话正在生成');
      const content: Object[] = [];
      if (part) content.push(part);
      if (text.trim()) content.push(mapOf(['type', 'text'], ['text', text.trim()]));
      if (projectContext) content.push(mapOf(['type', 'text'], ['text', projectContext]));
      await PureTalkLocalApi.call(this.endpoint, 'session.prompt',
        mapOf(['sessionId', 'mode', 'content', 'requestId', 'previewRevision'], [id, mode, content, item.requestId, previewRevision]));
      this.switchedSessions.delete(id);
      this.watchPrompt(item);
      PureTalkUiHost.composerSent?.(id, text);
      promptAction.showToast({ message: mode === 'steer' ? '已提交到当前任务' : '已加入发送队列' });
    } catch (_) {
      if (revision !== this.attachmentSendRevision) return;
      this.submittedAttachments.delete(id);
      this.latestPrompt.set(id, item.requestId);
      this.logPrompt(item, 'not-dispatched-' + stage);
      this.retainFailedPrompt(item);
      if (attachment && this.chrome.sessionId === id) this.attachmentError = '未发送，点发送重试';
      promptAction.showToast({ message: '发送失败，草稿已保留' });
    } finally {
      if (revision === this.attachmentSendRevision) {
        this.preparingAttachment = false;
        this.sendingWhileBusy = false;
      }
    }
  }

  private cancelAttachmentPreparation(): void {
    if (!this.preparingAttachment) return;
    this.attachmentSendRevision++;
    this.preparingAttachment = false;
    this.sendingWhileBusy = false;
    this.attachmentError = '已取消，附件仍保留';
  }

  private async projectContext(id: string): Promise<string> {
    const projects = await PureTalkProjects.list(this.endpoint);
    const project = projects.find((row: LocalProject) => row.sessions.includes(id));
    if (!project) return '';
    const manual = (await PureTalkProjects.read(project.id)).trim();
    const pinned = (await PureTalkProjects.references(project.id))
      .filter((row: ProjectReference): boolean => project.sessions.includes(row.sessionId))
      .map((row: ProjectReference): string => row.body);
    const context = [manual, ...pinned].filter((value: string): boolean => value.length > 0).join('\n\n');
    return context ? '【此项目中由用户固定的资料】\n' + context : '';
  }

  private async confirmRememberReply(id: string, messageId: string, body: string): Promise<void> {
    if (this.rememberingReply || id !== this.chrome.sessionId || !body.trim()) return;
    this.rememberingReply = true;
    try {
      const projects = await PureTalkProjects.list(this.endpoint);
      if (id !== this.chrome.sessionId) return;
      const project = projects.find((row: LocalProject): boolean => row.sessions.includes(id));
      if (!project) {
        promptAction.showToast({ message: '只有项目会话可以固定回复，独立对话可存为笔记' });
        return;
      }
      const excerpt = body.trim().slice(0, 520);
      const title = this.conversationTitle;
      this.getUIContext().showAlertDialog({
        title: '固定到「' + project.title + '」',
        message: '以下内容将用于本项目新会话的首条请求。\n\n' + excerpt,
        primaryButton: { value: '取消', action: (): void => {} },
        secondaryButton: { value: '固定', action: (): void => {
          PureTalkProjects.remember(project.id, id, messageId, title, excerpt)
            .then((): void => { promptAction.showToast({ message: '已固定，可在项目资料中移除' }); })
            .catch((error: Error): void => { promptAction.showToast({ message: error.message || '无法固定这条回复' }); });
        } }
      });
    } catch (_) {
      promptAction.showToast({ message: '无法读取当前项目，请重试' });
    } finally {
      this.rememberingReply = false;
    }
  }

  private async prepareAttachment(id: string, file: DraftAttachment): Promise<Record<string, Object>> {
    if (file.mediaType) {
      return mapOf(['type', 'name', 'mediaType', 'data'], ['image', file.name, file.mediaType, file.data]);
    }
    const result = await PureTalkLocalApi.call(this.endpoint, 'attachment.upload',
      mapOf(['sessionId', 'name', 'data'], [id, file.name, file.data]));
    const receipt = jsonString(result, 'receiptId');
    if (!receipt) throw new Error('文件上传失败');
    return mapOf(['type', 'receiptId'], ['file', receipt]);
  }

  private async chooseAttachment(photo: boolean): Promise<void> {
    if (this.choosingAttachment) return;
    this.choosingAttachment = true;
    const id = this.chrome.sessionId;
    try {
      const selected = await pickConversationAttachment(photo);
      if (selected) {
        if (this.chrome.sessionId === id) {
          this.attachment = selected;
          this.attachmentError = '';
        }
        else if (id) this.attachments.set(id, selected);
      }
    } catch (error) {
      promptAction.showToast({ message: (error as Error).message || '无法打开这份附件' });
    } finally {
      this.choosingAttachment = false;
    }
  }

  private async showStudyPhoto(id: string): Promise<void> {
    try {
      this.studyPhoto = await PureTalkStudyPhotos.read(id);
      this.openPanel('study-photo');
    } catch (_) {
      promptAction.showToast({ message: '找不到已保存的手写图' });
    }
  }

  private async prepareStudyReview(sessionId: string, prompt: string, id: string): Promise<void> {
    if (this.chrome.sessionId !== sessionId || this.sendingWhileBusy) return;
    if (this.attachment && this.attachment.id !== id) {
      promptAction.showToast({ message: '请先处理输入框里的待发附件' });
      return;
    }
    try {
      const image = await PureTalkStudyPhotos.read(id);
      if (this.chrome.sessionId !== sessionId || this.sendingWhileBusy ||
          (this.attachment && this.attachment.id !== id)) return;
      this.attachment = image;
      this.attachmentError = '';
      PureTalkUiHost.prefillStudyPrompt?.(prompt);
    } catch (_) {
      promptAction.showToast({ message: '找不到已保存的手写图' });
    }
  }

  private async saveReplyNote(id: string, body: string): Promise<void> {
    if (this.savingNote || !body.trim() || id !== this.chrome.sessionId) return;
    this.savingNote = true;
    try {
      const fresh = await PureTalkNoteStore.add(id, this.conversationTitle, body);
      promptAction.showToast({ message: fresh ? '已存入会话笔记' : '这条回复已保存' });
    } catch (error) {
      promptAction.showToast({ message: (error as Error).message || '无法保存笔记' });
    } finally {
      this.savingNote = false;
    }
  }

  private attachmentTarget(): string {
    if (this.catalogSessionId !== this.chrome.sessionId) return '';
    const selected = this.modelOptions.find((row: ComposerModelOption) => row.current);
    return selected ? selected.providerLabel + ' · ' + selected.label : '';
  }

  private async pickPreset(id: string, create: boolean): Promise<void> {
    if (create) {
      if (this.sessionId.length > 0 && this.sessionBlank) {
        promptAction.showToast({ message: '已经在新对话中' });
        return;
      }
      PureTalkShellBridge.send('newSessionWithPreset', id);
    } else {
      try {
        await PureTalkLocalApi.call(this.endpoint, 'agentPreset.select',
          mapOf(['agentId', 'agentPreset'], [this.sessionId, id]));
      } catch (_) {
        promptAction.showToast({ message: '无法应用预设，请确认会话仍未开始' });
        return;
      }
      this.refreshSession(this.sessionId);
      PureTalkShellBridge.send('reloadSettings', '');
    }
    this.loadPresetCatalog();
    this.showConversationPanel = false;
  }

  @Builder private embeddedPage() {
    Kuikly({
      pagerName: this.pageName ?? 'connection_setup',
      pagerData: this.pageData ?? {},
      delegate: this.kuiklyViewDelegate,
      nativeManager: globalNativeManager,
      onRenderException: (exception: Error, reason: ErrorReason) => {
        hilog.error(0x0000, 'Kuikly', 'render %{public}s %{public}s reason=%{public}s',
          exception.name, exception.message, JSON.stringify(reason));
        this.exception = exception.name;
      }
    })
  }

  private openSettings(): void {
    this.getUIContext().getFocusController().clearFocus();
    this.showConversationPanel = false;
    this.showSidebar = false;
    this.settingsDetail = false;
    this.showSettings = true;
  }

  private openConversation(id: string = ''): void {
    this.getUIContext().getFocusController().clearFocus();
    if (id.length === 0 && this.sessionId.length > 0 && this.sessionBlank) {
      promptAction.showToast({ message: '已经在新对话中' });
      return;
    }
    if (this.viewportWidth < 600) this.showSidebar = false;
    PureTalkShellBridge.send(id.length > 0 ? 'selectSession' : 'newSession', id);
  }

  @Builder private sidebarContent() {
    PureTalkHdsSidebar({
      endpoint: this.endpoint,
      open: this.showSidebar,
      selectedId: this.sessionId,
      topInset: this.viewportWidth < 600 ? this.getUIContext().px2vp(this.statusPixels) : 0,
      onClose: (): void => { this.showSidebar = false; },
      onNew: (): void => { this.openConversation(); },
      onOpenSettings: (): void => { this.openSettings(); },
      onSelect: (id: string): void => { this.openConversation(id); },
      onChanged: (id: string): void => { PureTalkShellBridge.send('reloadSessions', id); }
    })
  }

  private openPanel(panel: string): void {
    this.getUIContext().getFocusController().clearFocus();
    this.panel = panel;
    this.showConversationPanel = true;
  }

  private keyboardOverlap(): number {
    if (!this.composerFocused || this.keyboardTopPixels <= 0) return 0;
    return Math.max(0, this.contentBottom - this.getUIContext().px2vp(this.keyboardTopPixels));
  }

  private useStarter(text: string): void {
    if (!this.composerText.trim()) this.composerText = text;
    this.getUIContext().getFocusController().requestFocus(PURETALK_INPUT_ID);
  }

  @Builder private welcome() {
    Scroll() {
      Column({ space: 14 }) {
        Image($r('app.media.puretalk_logo')).width(76).height(58).objectFit(ImageFit.Contain)
          .accessibilityText('PureTalk Harness')
        Text('让梦想成为现实').fontSize(28).fontWeight(FontWeight.Bold).margin({ bottom: 3 })
          .fontColor($r('app.color.puretalk_text')).textAlign(TextAlign.Center)
        Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Center }) {
          Button('梳理一个计划', { buttonStyle: ButtonStyleMode.NORMAL })
            .fontSize(14).fontWeight(FontWeight.Medium).fontColor($r('app.color.puretalk_text'))
            .backgroundColor($r('app.color.puretalk_control')).margin(4)
            .onClick((): void => { this.useStarter('帮我把这个目标拆成几个可执行的步骤：'); })
          Button('解释一个概念', { buttonStyle: ButtonStyleMode.NORMAL })
            .fontSize(14).fontWeight(FontWeight.Medium).fontColor($r('app.color.puretalk_text'))
            .backgroundColor($r('app.color.puretalk_control')).margin(4)
            .onClick((): void => { this.useStarter('请用一个具体例子解释这个概念：'); })
        }.width('100%')
      }.width('100%').padding({ left: 22, right: 22, top: 24, bottom: 24 })
    }.width('100%').height('100%').align(Alignment.Center).scrollBar(BarState.Off)
      .backgroundColor($r('app.color.puretalk_page_bg'))
  }

  private closeReplyMenu(action: string): void {
    const callback = this.replySelection;
    this.replySelection = undefined;
    this.replyMenuOpen = false;
    callback?.(action);
  }

  @Builder private replyActions() {
    Menu() {
      MenuItem({ content: '另存回复' }).onClick((): void => { this.closeReplyMenu('export'); })
      MenuItem({ content: '存为笔记' }).onClick((): void => { this.closeReplyMenu('note'); })
      if (this.allowRemember) {
        MenuItem({ content: '记住这条' }).onClick((): void => { this.closeReplyMenu('remember'); })
      }
    }
    .menuItemDivider({ strokeWidth: LengthMetrics.vp(0.5), startMargin: LengthMetrics.vp(14),
      endMargin: LengthMetrics.vp(14), color: $r('sys.color.comp_divider') })
  }

  @Builder private contentPanel() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        Stack() {
          this.embeddedPage()
          if (this.chrome.welcome) this.welcome()
        }.width('100%').constraintSize({ maxWidth: 820 }).layoutWeight(1)
        if (!this.chrome.demo) {
          if (this.failedPrompt) {
            Row({ space: 8 }) {
              Text('发送失败 · ' + (this.failedPrompt.file?.name || this.failedPrompt.text))
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
                .fontSize(13).fontColor($r('app.color.puretalk_secondary'))
              Button('重试原请求', { buttonStyle: ButtonStyleMode.TEXTUAL })
                .enabled(!this.sendingWhileBusy && this.chrome.ready && !this.chrome.generating && !this.chrome.stopping)
                .onClick((): void => { if (this.failedPrompt) this.sendComposer(this.failedPrompt); })
              Button('关闭', { buttonStyle: ButtonStyleMode.TEXTUAL }).onClick((): void => {
                this.failedPrompts.delete(this.chrome.sessionId);
                this.failedPrompt = undefined;
              })
            }.width('100%').constraintSize({ maxWidth: 760 }).padding({ left: 16, right: 12 })
          }
          PureTalkComposer({
            draft: this.$composerText,
            model: this.chrome.model,
            mode: this.activePreset ? presetLabel(this.activePreset) : '',
            ready: this.chrome.ready,
            stopping: this.chrome.stopping,
            generating: this.chrome.generating,
            busySend: this.preferences.busySend,
            submitting: this.sendingWhileBusy,
            attachment: this.attachment,
            attachmentTarget: this.attachmentTarget(),
            attachmentError: this.attachmentError,
            preparingAttachment: this.preparingAttachment,
            choosingAttachment: this.choosingAttachment,
            skills: this.chrome.skills,
            bottomInset: this.getUIContext().px2vp(this.navigationPixels),
            usageMode: this.preferences.usage,
            usageTurns: this.usageTurns,
            usageSteps: this.usageSteps,
            usageTps: this.usageTps,
            usageTokens: this.usageTokens,
            usageCachePct: this.usageCachePct,
            usageContextPct: this.usageContextPct,
            modelOptions: this.modelOptions,
            presetOptions: this.presetOptions,
            menuBusy: this.menuBusy,
            menuHint: this.menuHint,
            presetSelectable: this.sessionBlank && this.sessionId.length > 0,
            currentModelName: this.currentModelName,
            currentEffortTitle: this.currentEffortTitle,
            currentProvider: this.currentProvider,
            currentModelId: this.currentModelId,
            currentEfforts: this.currentEfforts,
            onOpenModels: (): void => { this.loadModelCatalog(this.sessionId); },
            onOpenPresets: (): void => { this.loadPresetCatalog(); },
            onPickModel: (provider: string, model: string, effort: string): void => {
              this.requestModelSelection(provider, model, effort);
            },
            onPickPreset: (id: string, create: boolean): void => { this.pickPreset(id, create); },
            onSend: (): void => { this.sendComposer(); },
            onStop: (): void => { PureTalkShellBridge.send('stopNativeTurn'); },
            onPickAttachment: (photo: boolean): void => { this.chooseAttachment(photo); },
            onRemoveAttachment: (): void => { this.attachment = undefined; this.attachmentError = ''; },
            onPreviewAttachment: (): void => { if (this.attachment) this.openPanel('attachment'); },
            onCancelAttachment: (): void => { this.cancelAttachmentPreparation(); },
            onFocusChange: (focused: boolean): void => {
              this.composerFocused = focused;
              PureTalkShellBridge.send(focused ? 'focusNativeComposer' : 'blurNativeComposer');
            }
          })
        }
      }.width('100%').height('100%').padding({ bottom: this.keyboardOverlap() })
        .hitTestBehavior(this.showSettings || this.showConversationPanel ||
          (this.showSidebar && this.viewportWidth < 600) ? HitTestMode.None : HitTestMode.Default)
        .bindSheet($$this.showConversationPanel, this.conversationPanel(), {
          onDisappear: (): void => { this.finishPreview(false); this.finishCode(''); },
          height: this.viewportWidth >= 600 ? '82%' : SheetSize.LARGE,
          preferType: this.viewportWidth >= 600 ? SheetType.CENTER : SheetType.BOTTOM,
          width: this.viewportWidth >= 600 ? Math.min(680, this.viewportWidth - 64) : undefined,
          showClose: false,
          dragBar: this.viewportWidth < 600,
          backgroundColor: $r('app.color.puretalk_page_bg')
        })
      // Out-of-flow anchor for the Kuikly action. Never resize or re-key the conversation list.
      Row().width(20).height(20).position({ x: this.menuX, y: this.menuY })
        .hitTestBehavior(HitTestMode.None)
        .bindMenu(this.replyMenuOpen, this.replyActions(), {
          placement: Placement.BottomLeft,
          systemMaterial: uiMaterial.isImmersiveMaterialSupported() ?
            new uiMaterial.ImmersiveMaterial({ style: uiMaterial.ImmersiveStyle.THICK, lightEffect: {} }) : undefined,
          onDisappear: (): void => { this.closeReplyMenu(''); }
        })
      if (this.showSidebar && this.viewportWidth < 600) {
        Column().width('100%').height('100%').backgroundColor('#33000000')
          .onClick((): void => { this.showSidebar = false; })
      }
    }.width('100%').height('100%')
      .onTouch((event: TouchEvent): void => {
        if (event.type === TouchType.Down && event.touches.length > 0) {
          this.touchX = event.touches[0].x;
          this.touchY = event.touches[0].y;
        }
      })
      .gesture(
        PanGesture({ direction: PanDirection.Right, distance: 60 })
          .onActionStart((): void => {
            if (this.viewportWidth < 600 && !this.showSidebar &&
                !this.showConversationPanel && !this.showSettings) {
              this.showSidebar = true;
            }
          })
      )
      .onAreaChange((_oldArea: Area, area: Area): void => {
        const bottom = Number(area.globalPosition.y) + Number(area.height);
        if (Number.isFinite(bottom)) this.contentBottom = bottom;
      })
  }

  private finishCode(value: string): void {
    const done = this.codeDone;
    this.codeDone = undefined;
    if (done) {
      this.showConversationPanel = false;
      done(value);
    }
  }

  @Builder private conversationPanel() {
    if (this.panel === 'code-repair') {
      PythonRepair({ endpoint: this.endpoint, draft: this.repairDraft,
        done: (value: string) => { this.finishCode(value); } })
    } else if (this.panel === 'code-edit' || this.panel === 'html-preview') {
      Column({ space: 12 }) {
        Row({ space: 8 }) {
          Text(this.panel === 'code-edit' ? '编辑代码' : '静态预览').fontSize(20)
            .fontColor($r('app.color.puretalk_text')).layoutWeight(1)
          Button('关闭', { buttonStyle: ButtonStyleMode.TEXTUAL }).onClick(() => { this.finishCode(''); })
          if (this.panel === 'code-edit') {
            Button('应用修改').enabled(this.codeDraft.trim().length > 0)
              .onClick(() => { this.finishCode(this.codeDraft); })
          }
        }.width('100%')
        if (this.panel === 'code-edit') {
          TextArea({ text: this.codeDraft }).fontFamily('monospace').fontSize(14).maxLength(32768)
            .onChange((value: string) => { this.codeDraft = value; }).layoutWeight(1).width('100%')
        } else {
          Scroll() { StaticPage({ source: this.codeDraft }) }.layoutWeight(1).width('100%').align(Alignment.TopStart)
        }
      }.width('100%').height('100%').padding(16)
    } else if (this.panel === 'confirm-context') {
      Column({ space: 12 }) {
        Text('确认发送给新服务商').fontSize(20).fontWeight(FontWeight.Bold).width('100%')
          .fontColor($r('app.color.puretalk_text'))
        Text(this.previewDestination).fontSize(15).width('100%').fontColor($r('app.color.puretalk_secondary'))
        List({ space: 12 }) {
          ForEach(this.previewRows, (row: string) => {
            ListItem() {
              Text(row).fontSize(14).width('100%').padding(12).fontColor($r('app.color.puretalk_text'))
                .backgroundColor($r('app.color.puretalk_card')).borderRadius(12)
            }
          }, (_row: string, index: number) => index.toString())
        }.layoutWeight(1).width('100%')
        Row({ space: 12 }) {
          Button('取消', { buttonStyle: ButtonStyleMode.NORMAL }).layoutWeight(1).onClick((): void => { this.finishPreview(false); })
          Button('确认发送').layoutWeight(1).onClick((): void => { this.finishPreview(true); })
        }.width('100%')
      }.padding(16).width('100%').height('100%')
    } else if (this.panel === 'notes') {
      PureTalkNotes({
        onBack: (): void => { this.panel = 'details'; },
        onSource: (sessionId: string): void => {
          this.showConversationPanel = false;
          this.openConversation(sessionId);
        }
      })
    } else if (this.panel === 'study-photo' && this.studyPhoto) {
      Column({ space: 12 }) {
        Row({ space: 8 }) {
          Text('手写图').fontSize(20).fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.puretalk_text')).layoutWeight(1)
          Button('关闭', { buttonStyle: ButtonStyleMode.TEXTUAL })
            .onClick((): void => { this.showConversationPanel = false; this.studyPhoto = undefined; })
        }.width('100%')
        Image('data:' + this.studyPhoto.mediaType + ';base64,' + this.studyPhoto.data)
          .objectFit(ImageFit.Contain).width('100%').layoutWeight(1).accessibilityText(this.studyPhoto.name)
      }.padding(16).width('100%').height('100%')
    } else if (this.panel === 'attachment' && this.attachment) {
      PureTalkArtifactViewer({ draft: this.attachment, onClose: (): void => { this.showConversationPanel = false; } })
    } else if (this.panel === 'file') {
      PureTalkArtifactViewer({
        endpoint: this.endpoint, link: this.artifactLink, sessionId: this.sessionId,
        onBrowse: (): void => { this.detailsTab = 2; this.panel = 'details'; },
        onClose: (): void => {
          if (this.artifactFromList) this.panel = 'details';
          else this.showConversationPanel = false;
        }
      })
    } else if (this.panel === 'model') {
      PureTalkModelPicker({
        endpoint: this.endpoint,
        sessionId: this.modelPickerSessionId,
        onPicked: (_label: string, _provider: string, _model: string): void => {
          if (this.currentProvider !== _provider) this.switchedSessions.add(this.modelPickerSessionId);
          this.loadModelCatalog(this.modelPickerSessionId);
          this.showConversationPanel = false;
          PureTalkShellBridge.send('modelSelected');
        },
        onOpenProviders: (): void => { this.openSettings(); },
        onClose: (): void => { this.showConversationPanel = false; }
      })
    } else if (this.panel === 'presets') {
      PureTalkAgentPresets({
        endpoint: this.endpoint,
        currentPreset: this.activePreset,
        canSelect: this.sessionBlank && this.sessionId.length > 0,
        onPick: (id: string, create: boolean): Promise<void> => this.pickPreset(id, create),
        onClose: (): void => { this.showConversationPanel = false; }
      })
    } else {
      this.conversationDetails()
    }
  }

  @Builder private conversationDetails() {
    Column() {
      PureTalkHdsHeader({
        title: '会话详情',
        actionIcon: $r('sys.symbol.square_and_pencil'),
        actionLabel: '笔记',
        onAction: (): void => { this.panel = 'notes'; },
        onClose: (): void => { this.showConversationPanel = false; }
      })
      HdsTabs({ barPosition: BarPosition.Start, index: this.detailsTab }) {
        TabContent() {
          PureTalkTrajectory({ endpoint: this.endpoint, sessionId: this.sessionId, revision: this.traceRevision })
        }.tabBar('轨迹')
        TabContent() {
          this.sessionOverview()
        }.tabBar('用量与权限')
        TabContent() {
          PureTalkWorkspaceFiles({ endpoint: this.endpoint, sessionId: this.sessionId, onOpen: (path: string): void => {
            this.artifactLink = encodeURI('./' + path);
            this.artifactFromList = true;
            this.panel = 'file';
          } })
        }.tabBar('工作区文件')
        TabContent() {
          PureTalkProjectMemory({
            endpoint: this.endpoint, sessionId: this.sessionId,
            onOpenSession: (id: string): void => {
              this.showConversationPanel = false;
              PureTalkShellBridge.send('reloadSessions', id);
            }
          })
        }.tabBar('项目资料')
      }.barHeight(44).barBackgroundColor($r('app.color.puretalk_page_bg'))
        .barOverlap(false)
        .onChange((value: number): void => { this.detailsTab = value; })
        .width('100%').layoutWeight(1)
    }.width('100%').height('100%')
  }

  @Builder private sessionOverview() {
    Scroll() {
      Column({ space: 10 }) {
        if (this.preferences.usage !== 'off') {
          HdsListItemCard({
            textItem: { primaryText: { text: '性能与用量' },
              secondaryText: { text: (this.preferences.usage === 'compact' ? this.usageSummary : this.usage) ||
                '生成回复后显示可用的会话数据' } }
          }).width('100%')
        }
        HdsListItemCard({
          textItem: { primaryText: { text: '会话权限' },
            secondaryText: { text: this.permission ? '内核预设 · ' + this.permission :
              'Agent 的文件访问和系统能力遵循鸿蒙应用沙箱与系统授权。' } }
        }).width('100%')
      }.padding(16).width('100%')
    }.width('100%').height('100%')
  }

  @Builder private settingsContent() {
    PureTalkSettingsSheet({
      endpoint: this.endpoint,
      detailOpen: this.   $settingsDetail,
      dismissDetailTick: this.closeDetailTick,
      onClose: (): void => { this.showSettings = false; this.settingsDetail = false; }
    })
  }

  @Builder private hdsHome() {
    HdsNavigation(this.nativeStack) {
      HdsSideBar({
        sideBarPanelBuilder: (): void => { this.sidebarContent(); },
        contentPanelBuilder: (): void => { this.contentPanel(); },
        sideBarContainerType: SideBarContainerType.AUTO,
        sideBarWidth: 300,
        isShowSideBar: this.showSidebar,
        contentAreaMask: false,
        isSideBarBlur: false,
        scaleContentEnabled: false,
        $isShowSideBar: (visible: boolean): void => { this.showSidebar = visible; },
        onChange: (visible: boolean): void => { this.showSidebar = visible; }
      }).width('100%').height('100%')
    }
    .mode(NavigationMode.Stack)
    .titleMode(HdsNavigationTitleMode.MINI)
    .titleBar({
      avoidLayoutSafeArea: true,
      enableComponentSafeArea: false,
      style: {
        blurStrategy: BlurStrategy.ENABLE,
        scrollEffectOpts: {
          enableScrollEffect: true,
          scrollEffectType: ScrollEffectType.IMMERSIVE_GRADIENT_BLUR,
          blurEffectiveStartOffset: LengthMetrics.vp(0),
          blurEffectiveEndOffset: LengthMetrics.vp(56)
        },
        systemMaterialEffect: {
          materialType: hdsMaterial.MaterialType.IMMERSIVE,
          materialLevel: hdsMaterial.MaterialLevel.EXQUISITE
        },
        originalStyle: {
          backgroundStyle: {
            backgroundColor: $r('app.color.puretalk_bar_glass'),
            maskExtraHeight: 0,
            blurRadius: 36
          },
          contentStyle: {
            titleStyle: { mainTitleColor: $r('app.color.puretalk_text') },
            backIconStyle: { iconColor: $r('app.color.puretalk_text') },
            menuStyle: { iconColor: $r('app.color.puretalk_text') }
          }
        },
        scrollEffectStyle: {
          backgroundStyle: {
            backgroundColor: $r('app.color.puretalk_bar_glass'),
            maskExtraHeight: 0,
            blurRadius: 36
          },
          contentStyle: {
            titleStyle: { mainTitleColor: $r('app.color.puretalk_text') },
            backIconStyle: { iconColor: $r('app.color.puretalk_text') },
            menuStyle: { iconColor: $r('app.color.puretalk_text') }
          }
        }
      },
      content: {
        divider: { showType: DividerShowType.OFF },
        title: { mainTitle: this.chrome.welcome ? 'PureTalk Harness' : this.conversationTitle || 'PureTalk Harness' },
        backIcon: {
          icon: $r('sys.symbol.line_3_horizontal'),
          label: '会话',
          action: (): void => {
            this.getUIContext().getFocusController().clearFocus();
            this.showSidebar = !this.showSidebar;
          }
        },
        menu: {
          maxCount: 2,
          value: [
            {
              content: {
                icon: $r('sys.symbol.clock'),
                label: '会话详情',
                action: (): void => { this.openPanel('details'); }
              }
            },
            {
              content: {
                icon: $r('sys.symbol.square_and_pencil'),
                label: '新会话',
                action: (): void => { this.openConversation(); }
              }
            }
          ]
        }
      }
    })
    .width('100%')
    .height('100%')
    .hideTitleBar(this.showSidebar && this.viewportWidth < 600, true)
    .opacity(this.homeOpacity)
    .onAppear(() => {
      if (this.homeOpacity === 1) return;
      setTimeout(() => {
        if (!this.pageClosed) this.getUIContext().animateTo({ duration: 240, curve: Curve.EaseOut },
          () => { this.homeOpacity = 1; });
      }, 32);
    })
    .backgroundColor($r('app.color.puretalk_page_bg'))
    .onAreaChange((_oldArea: Area, area: Area): void => {
      const width = Number(area.width);
      if (Number.isFinite(width) && width > 0) this.viewportWidth = width;
    })
    .bindSheet($$this.showSettings, this.settingsContent(), {
      height: this.viewportWidth >= 600 ? '82%' : '88%',
      preferType: this.viewportWidth >= 600 ? SheetType.CENTER : SheetType.BOTTOM,
      width: this.viewportWidth >= 600 ? Math.min(600, this.viewportWidth - 64) : undefined,
      dragBar: this.viewportWidth < 600,
      showClose: false,
      maskColor: '#520E1524',
      backgroundColor: $r('app.color.puretalk_page_bg'),
      onWillDismiss: (action: DismissSheetAction): void => {
        if (PureTalkUiHost.dismissSettingsEditor?.()) return;
        if (this.settingsDetail) this.closeDetailTick++;
        else action.dismiss();
      }
    })
  }

  build() {
    Stack() {
      if (!this.consentChecked) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor($r('app.color.start_window_background'))
      } else if (!this.consentGiven) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor($r('app.color.start_window_background'))
      } else if (this.localStartup) {
        Column({ space: 12 }) {
          Image($r('app.media.startIcon'))
            .width(64)
            .height(46)
            .objectFit(ImageFit.Contain)
          Text(this.localStartup)
            .fontSize(14)
            .fontColor('#475467')
            .textAlign(TextAlign.Center)
        }
        .padding(24)
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor($r('app.color.start_window_background'))
      } else if (this.welcomeProvider) {
        ProviderWelcome({ endpoint: this.endpoint, enter: () => {
          this.homeOpacity = 0;
          this.welcomeProvider = false;
        } })
      } else if (this.nativeHds) {
        this.hdsHome()
        if (this.pythonJob) {
          PureTalkPython({ job: this.pythonJob, release: () => { this.pythonJob = undefined; } })
        }
      } else {
        this.embeddedPage()
      }
      if (this.exception) {
        Text(this.exception)
          .fontSize(12)
          .fontColor(Color.Red)
          .maxLines(2)
          .margin({ top: 8, left: 12, right: 12 })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.puretalk_page_bg'))
    .expandSafeArea(this.nativeHds ? [SafeAreaType.SYSTEM] : [SafeAreaType.KEYBOARD], [SafeAreaEdge.TOP])
  }

  onPageShow(): void {
    this.kuiklyViewDelegate.pageDidAppear();
  }

  onPageHide(): void {
    this.kuiklyViewDelegate.pageDidDisappear();
  }

  onBackPress(): boolean {
    if (this.resolvePreview) {
      this.finishPreview(false);
      return true;
    }
    if (this.showConversationPanel) {
      if (this.panel === 'file' && this.artifactFromList) this.panel = 'details';
      else this.showConversationPanel = false;
      return true;
    }
    if (this.showSettings) {
      if (PureTalkUiHost.dismissSettingsEditor?.()) return true;
      if (this.settingsDetail) this.closeDetailTick++;
      else this.showSettings = false;
      return true;
    }
    if (this.nativeHds && this.showSidebar && this.viewportWidth < 600) {
      this.showSidebar = false;
      return true;
    }
    return false;
  }
}
