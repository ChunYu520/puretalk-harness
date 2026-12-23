import { BlurStrategy, HdsListItemCard, HdsNavDestination, ScrollEffectType, SuffixSwitch, SuffixText, SuffixTextAndArrow, hdsMaterial } from '@kit.UIDesignKit';
import { bundleManager, common } from '@kit.AbilityKit';
import { updateManager } from '@kit.AppGalleryKit';
import { DshKernelImport } from '../kuikly/native/DshKernelImport';
import { DshKernelUpdate, KernelUpdate } from '../kuikly/native/DshKernelUpdate';
import { DSH_SHA256 } from '../kuikly/native/DshRuntimeId';
import { curves } from '@kit.ArkUI';
import { LocalDshEndpoint } from '../kuikly/native/DshLocalHost';
import { PureTalkLocalApi } from '../kuikly/native/PureTalkLocalApi';
import { PureTalkShellBridge } from '../kuikly/native/PureTalkShellBridge';
import { asRecord, jsonBool, jsonNumber, jsonObject, jsonString, mapOf } from '../kuikly/native/DshJson';
import { defaultChatPreferences, PureTalkPreferences } from './PureTalkPreferences';
import { PureTalkUiHost } from './PureTalkUiHost';
import { SettingsChoiceRow, SettingsEditorCard } from './PureTalkSettingsDialogCard';
import { presetLabel } from './PureTalkAgentPresets';

interface SettingRow {
  id: string;
  title: string;
  description: string;
}

interface PluginRow extends SettingRow {
  moduleName: string;
  phase: string;
  entryId: string;
  enabled: boolean;
  togglable: boolean;
}

interface PluginGroup {
  id: string;
  label: string;
  rows: PluginRow[];
}

function localizedPluginText(meta: Record<string, Object>, key: string): string {
  const value = meta[key];
  if (typeof value === 'string') return value;
  const localized = jsonObject(meta, key);
  return jsonString(localized, 'zh-cn', jsonString(localized, 'zh', jsonString(localized, 'en')));
}

class Field {
  key: string;
  namespace: string;
  label: string;
  min: number;
  max: number;
  choices: Record<string, string>;
  description: string;

  constructor(namespace: string, key: string, label: string, min: number = 1, max: number = 2147483647,
    choices: Record<string, string> = {}, description: string = '') {
    this.namespace = namespace;
    this.key = key;
    this.label = label;
    this.min = min;
    this.max = max;
    this.choices = choices;
    this.description = description;
  }
}

interface ModelChoice {
  id: string;
  provider: string;
  label: string;
  providerLabel: string;
}

const sections: SettingRow[] = [
  { id: 'models', title: '模型服务商', description: '自定义 API、凭据和默认模型' },
  { id: 'agents', title: '智能体与工具', description: '默认预设、工具并发和子智能体' },
  { id: 'web', title: '联网搜索', description: '搜索来源、频率和计费方式' },
  { id: 'appearance', title: '通用与外观', description: '主题、字号、工作步骤和发送行为' },
  { id: 'plugins', title: '内核插件', description: '随应用安装的插件和运行状态' },
  { id: 'kernel', title: '内核管理', description: '检查更新、导入和恢复内置内核' },
  { id: 'about', title: '关于 PureTalk Harness', description: '' },
];
const BOOL_OPTIONS: Record<string, string> = { 'true': '开启', 'false': '关闭' };
const BILLING_OPTIONS: Record<string, string> = { 'auto': '自动', 'account': '账号', 'api-key': 'API Key' };
const THEME_OPTIONS: Record<string, string> = { 'light': '浅色', 'dark': '深色', 'system': '跟随系统' };
const WORK_STEP_OPTIONS: Record<string, string> = { 'full': '详细', 'compact': '仅工具调用', 'replies': '仅回复与思考' };
const BUSY_SEND_OPTIONS: Record<string, string> = { 'queue': '排队发送', 'steer': '插队到当前任务' };
const USAGE_OPTIONS: Record<string, string> = { 'detailed': '详细', 'compact': '精简', 'off': '关闭' };
export const PRIVACY_POLICY_TEXT =
  'PureTalk Harness 用户隐私政策\n\n' +
  '更新日期：2026年12月11日\n生效日期：2026年12月11日\n\n' +
  'PureTalk Harness 是由重庆玲雨栖信息技术有限公司（以下简称“我们”）为您提供的，用于 DeepSeek Harness 鸿蒙客户端、支持接入自有模型服务的应用。本隐私声明由我们为处理您的个人信息而制定。\n' +
  '我们非常重视您的个人信息和隐私保护，将会按照法律要求和业界成熟的安全标准，为您的个人信息提供相应的安全保护措施。\n\n' +
  '请您仔细阅读此次隐私声明的更新内容：\n' +
  '版本变更说明：首个版本，初始发布（版本 1.0，2026年12月11日）。\n\n' +
  '您可以通过访问隐私声明摘要快速了解应用收集、使用个人信息的目的、方式、范围：\n' +
  '1. 会话、附件、笔记与配置默认仅保存在您的设备本地；\n' +
  '2. 仅当您主动发送消息时，相关内容才会提供给您选择的模型服务商；\n' +
  '3. 应用不含广告或行为分析 SDK，不出售您的个人信息；\n' +
  '4. 您可以随时在应用内删除内容、清除数据或卸载应用。\n\n' +
  '除上述主要功能外，我们在提供服务过程还涉及如下处理活动：\n\n' +
  '1. 我们如何收集和使用您的个人信息\n' +
  '我们仅在有合法性基础的情形下才会使用您的个人信息。根据适用的法律，我们可能会基于您的同意、为履行/订立您与我们的合同所必需、履行法定义务所必需等合法性基础，使用您的个人信息。\n' +
  '1.1 对话与会话管理：处理您输入的会话内容、会话时间、轮次与用量统计，用于生成回复、展示历史记录与会话详情。\n' +
  '1.2 图片与文件附件：仅当您主动拍照或选择文件时，处理相应图片与文件，用于解析内容并随本次请求发送给您选择的模型服务商。\n' +
  '1.3 笔记、项目资料与工作区文件：处理您创建或导入的内容，用于在本地为您提供笔记、项目记忆与文件管理功能。\n' +
  '1.4 模型服务商配置：处理您填写的服务商名称、接口地址、模型 ID 与 API Key，用于连接您选择的模型服务；API Key 通过系统凭据服务保存。\n' +
  '1.5 应用设置与网络状态：处理主题、字号、工作步骤等设置以恢复您的偏好；读取网络连接状态与 Wi-Fi 信息以判断服务可用性。\n' +
  '1.6 个性化推荐说明：本应用不提供个性化推荐，不基于您的行为进行用户画像。\n' +
  '1.7 广告和营销说明：本应用不展示广告，不进行营销推送，不包含广告 SDK。\n\n' +
  '2. 设备权限调用\n' +
  '2.1 网络访问（INTERNET）：用于连接您配置的模型服务商、获取模型回复。\n' +
  '2.2 获取网络状态（GET_NETWORK_INFO、GET_WIFI_INFO）：用于判断当前网络是否可用并提示连接异常，不用于识别您的身份。\n' +
  '2.3 相机（CAMERA）：仅当您主动拍照用于提问时调用；您也可以改用相册选择图片。\n' +
  '您可以在系统设置中随时关闭上述权限。关闭网络权限将无法使用对话功能；关闭相机权限仅影响拍照提问，不影响其他功能。\n\n' +
  '3. 对未成年人的保护\n' +
  '若您是未满十四周岁的未成年人，应在监护人同意和指导下使用本应用。监护人发现未成年人未经同意使用本应用的，可联系我们删除相关数据或停止使用。\n\n' +
  '4. 与第三方共享\n' +
  '4.1 模型服务商：仅在您主动发送消息时，将本次请求所需的会话内容与附件提供给您选择的模型服务商（如 DeepSeek 官方服务或您自行添加的兼容服务商），用于生成回复。其处理行为受其自身隐私政策约束。\n' +
  '4.2 系统服务：拍照、选择文件、系统预览由鸿蒙系统能力完成，受系统隐私规则约束。\n' +
  '4.3 我们不会出售您的个人信息，也不会向无关第三方共享；除法律法规要求或司法机关、行政机关依法提出要求外，不会对外提供。\n\n' +
  '5. 第三方 SDK\n' +
  '本应用不集成广告、统计或行为分析类第三方 SDK。应用包含 DeepSeek Harness 等开源组件，相关组件按其开源许可证在本地运行；模型服务商属于您自行选择的第三方服务，不属于本应用集成的 SDK。\n\n' +
  '6. 管理您的个人信息\n' +
  '6.1 您可以在应用内查看、修改、删除会话、笔记、项目资料与工作区文件，管理模型服务商配置与权限。\n' +
  '6.2 本应用不提供账号注册，不存在账户注销流程；您可以通过清除应用数据或卸载应用删除全部本地数据。\n' +
  '6.3 如需行使查阅、复制、更正、删除、撤回同意等权利，可通过本声明“如何联系我们”章节所述方式与我们联系。\n\n' +
  '7. 信息存储地点及期限\n' +
  '7.1 存储地点：上述信息保存在您设备上的应用私有目录中，由系统应用沙箱保护，不传输至我们的服务器。\n' +
  '7.2 存储期限：保存至您在应用内删除相应内容、清除应用数据或卸载本应用；删除后通常无法恢复。\n' +
  '7.3 跨境处理：本应用不将您的个人信息传输至中国境外。您选择的模型服务商可能位于其他国家和地区，其数据处理适用该服务商的政策。\n\n' +
  '8. 开发者自定义章节\n' +
  '8.1 本应用在本机运行 DSH 内核，会话与模型请求由本机发起；我们不运营存储您会话内容的云端服务。\n' +
  '8.2 模型服务由您自行配置，服务可用性、计费与内容安全由相应服务商负责。\n\n' +
  '9. 如何联系我们\n' +
  '运营者：重庆玲雨栖信息技术有限公司\n' +
  '联系邮箱：xingyou163@outlook.com\n' +
  '注册地址：重庆市璧山区璧青北路1001号附151号\n' +
  '我们会在收到您的请求后尽快回复。\n' +
  '如果您对我们的回复不满意，特别是当个人信息处理行为损害了您的合法权益时，您还可以通过向有管辖权的人民法院提起诉讼、向行业自律协会或政府相关管理机构投诉等外部途径解决。\n\n' +
  '10. 隐私政策生效日期\n' +
  '生效日期：2026年12月11日';export const TERMS_OF_USE_TEXT =
  'PureTalk Harness 使用条款\n\n' +
  '更新日期：2026年12月11日\n生效日期：2026年12月11日\n\n' +
  '欢迎使用 PureTalk Harness（以下简称“本应用”）。本应用由重庆玲雨栖信息技术有限公司（以下简称“我们”）提供。你下载、安装或使用本应用，即表示你已阅读并同意本条款。若你不同意，请停止使用。\n\n' +
  '一、服务内容\n' +
  '本应用是 DeepSeek Harness（DSH）面向鸿蒙的客户端移植版本，在本机运行 DSH 内核，并连接你自行配置的模型服务商。我们不直接提供大模型服务，生成内容由你选择的第三方模型产生。\n\n' +
  '二、你的配置与费用\n' +
  '1. 你需要自行准备模型服务商账号、接口地址、模型 ID 与 API Key，并保证其合法有效。\n' +
  '2. API Key 的保管责任由你承担；因泄露造成的损失由你自行承担。\n' +
  '3. 模型服务商可能就其服务收费，具体费用、结算与发票由该服务商负责。\n\n' +
  '三、使用规范\n' +
  '你不得利用本应用从事违法活动，不得上传或生成侵犯他人权益、危害网络安全、传播恶意代码或违反公序良俗的内容；不得绕过权限、攻击服务或干扰他人使用。因你的输入、配置或使用行为产生的责任由你承担。\n\n' +
  '四、AI 生成内容\n' +
  '1. 生成内容由模型自动产生，可能存在错误、过时或不完整，不应作为医疗、法律、金融等专业建议。\n' +
  '2. 你应在使用生成内容前自行核实，并对其最终使用结果负责。\n' +
  '3. 本应用可展示模型、用量与来源信息，但不保证生成内容的准确性、适用性或可用性。\n\n' +
  '五、第三方服务与开源组件\n' +
  '1. 模型服务商、系统相机、文件选择与系统预览等属于第三方或系统能力，受其各自条款与隐私政策约束。\n' +
  '2. 本应用包含开源组件，相关组件按其许可证提供，许可证文本随应用或源码保留。\n\n' +
  '六、知识产权\n' +
  '1. 本应用的软件、界面与标识归我们或相关权利人所有。\n' +
  '2. 你输入的会话、附件与笔记归你所有；你授权我们在提供本应用功能所必需的范围内处理这些内容，包括按你的操作发送给你选择的模型服务商。\n' +
  '3. 你不得复制、反向工程、出售或未经授权分发本应用的软件，法律法规或开源许可证另有规定的除外。\n\n' +
  '七、服务变更与终止\n' +
  '我们可能更新、暂停或终止部分功能。因你违反本条款、法律法规或第三方服务规则，我们可限制或终止你对本应用的使用。\n\n' +
  '八、免责声明与责任限制\n' +
  '1. 本应用按“现状”提供。在法律允许的最大范围内，我们不对因使用或无法使用本应用、模型生成内容或第三方服务造成的间接损失承担责任。\n' +
  '2. 因不可抗力、网络故障、设备故障、模型服务商原因导致的服务中断或数据损失，我们将尽力协助，但不承担超出法律规定的责任。\n\n' +
  '九、未成年人\n' +
  '未成年人应在监护人同意和指导下使用本应用。\n\n' +
  '十、条款更新\n' +
  '我们可能适时修订本条款，并通过应用内提示等合理方式告知。修订后的条款自公布之日起生效；你继续使用即视为接受。\n\n' +
  '十一、法律适用与争议解决\n' +
  '本条款适用中华人民共和国法律（不含冲突法）。因本条款产生的争议，双方应协商解决；协商不成的，可向重庆玲雨栖信息技术有限公司住所地有管辖权的人民法院提起诉讼。\n\n' +
  '十二、联系我们\n' +
  '运营者：重庆玲雨栖信息技术有限公司\n' +
  '联系邮箱：xingyou163@outlook.com\n' +
  '注册地址：重庆市（详细地址以营业执照为准）';
const LOCAL_FIELDS: Field[] = [
  new Field('local', 'theme', '外观', 0, 0, THEME_OPTIONS),
  new Field('local', 'workSteps', '工作步骤展示', 0, 0, WORK_STEP_OPTIONS,
    '调整聊天中显示的上下文与工具记录'),
  new Field('local', 'busySend', '繁忙时的发送行为', 0, 0, BUSY_SEND_OPTIONS,
    'Agent 生成时仍可发送，停止按钮独立操作'),
  new Field('local', 'usage', '性能与用量', 0, 0, USAGE_OPTIONS,
    '调整对话底部与会话详情里的统计信息')
];

@Component
export struct PureTalkHdsSettings {
  endpoint: LocalDshEndpoint = { port: 0, token: '' };
  section: string = '';
  onBack: () => void = (): void => {};
  onClose: () => void = (): void => {};
  @State private namespaces: Record<string, Object> = {};
  @State private fields: Field[] = [];
  @State private models: ModelChoice[] = [];
  @State private pluginGroups: PluginGroup[] = [];
  @State private activePluginGroup: number = 0;
  @State private pluginDetails: string = '';
  @State private pluginError: string = '';
  @State private pluginOpen: boolean = false;
  @State private pluginScale: number = 1;
  @State private pluginOpacity: number = 1;
  @State private pluginMaskOpacity: number = 1;
  @State private pluginId: string = '';
  @State private pluginTitle: string = '';
  @State private pluginDesc: string = '';
  @State private pluginModule: string = '';
  @State private pluginPhase: string = '';
  @State private pluginEnabled: boolean = false;
  @State private pluginEntryId: string = '';
  @State private selectingModel: boolean = false;
  @State private editing: Field | undefined = undefined;
  @State private dialogOpen: boolean = false;
  @State private draft: string = '';
  @State private form: string = '';
  @State private providerName: string = '';
  @State private providerUrl: string = '';
  @State private modelId: string = '';
  @State private apiKey: string = '';
  @State private providerId: string = '';
  @State private providerImages: boolean = false;
  private providerImagesEdited: boolean = false;
  @State private providerConfigured: Record<string, Object> = {};
  @State private nativeValues: Record<string, Object> = {};
  @State private status: string = '';
  @State private busy: boolean = false;
  @State private query: string = '';
  @StorageProp('puretalk_status_px') private statusPixels: number = 0;
  @StorageProp('puretalk_keyboard_top_px') private keyboardTopPixels: number = 0;
  @State private viewportHeight: number = 0;
  @State private dialogCardHeight: number = 0;
  @State private coverMaskOpacity: number = 0;
  @State private appVersion: string = '';
  @State private checkingUpdate: boolean = false;
  @State private marketStatus: string = '';
  @State private importing: boolean = false;
  @State private kernelStatus: string = DshKernelImport.notice;
  @State private kernelChecking: boolean = false;
  @State private automaticKernel: boolean = false;
  @State private kernelMessage: string = '';
  @State private candidate: KernelUpdate | undefined = undefined;
  @State private pendingKernel: string = DshKernelImport.pending;

  private async checkMarketUpdate(): Promise<void> {
    if (this.checkingUpdate) return;
    this.checkingUpdate = true;
    this.marketStatus = '正在联系应用市场…';
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const result = await updateManager.checkAppUpdate(context);
      if (result.updateAvailable === updateManager.UpdateAvailableCode.LATER_VERSION_NOT_EXIST) {
        this.marketStatus = '应用市场暂未提供更新';
      } else if (result.updateAvailable === updateManager.UpdateAvailableCode.LATER_VERSION_EXIST) {
        const shown = await updateManager.showUpdateDialog(context);
        this.marketStatus = shown === updateManager.ShowUpdateResultCode.SHOW_DIALOG_SUCCESS ?
          '已打开应用市场更新提示' : '发现新版本，请前往应用市场更新';
      } else {
        this.marketStatus = '暂时无法确认应用版本，请稍后重试';
      }
    } catch (_) {
      this.marketStatus = '无法检查更新，请检查网络或前往应用市场查看';
    } finally {
      this.checkingUpdate = false;
    }
  }

  private async checkKernel(): Promise<void> {
    if (this.kernelChecking || this.importing || DshKernelImport.busy || this.pendingKernel) return;
    this.kernelChecking = true;
    this.candidate = undefined;
    this.kernelMessage = '正在查询 GitHub Releases…';
    try {
      this.candidate = await DshKernelUpdate.check();
      this.kernelMessage = this.candidate ? '可更新至 ' + this.candidate.version +
        (this.candidate.version.includes('-rc.') ? '（预发布）' : '') : '暂无更高版本的兼容内核';
    } catch (_) {
      this.kernelMessage = '无法检查内核更新，请检查 GitHub 连接或稍后重试';
    } finally {
      this.kernelChecking = false;
    }
  }

  private async downloadKernel(): Promise<void> {
    if (!this.candidate || this.importing || DshKernelImport.busy || this.pendingKernel) return;
    this.importing = true;
    this.kernelMessage = '准备下载…';
    this.kernelStatus = '';
    try {
      await DshKernelUpdate.download(this.getUIContext().getHostContext() as common.UIAbilityContext,
        this.candidate, (percent: number) => {
          this.kernelMessage = percent === 100 ? '正在验证签名并解压…' : '正在下载 ' + percent + '%';
        });
      this.pendingKernel = DshKernelImport.pending;
      this.kernelStatus = DshKernelImport.notice;
      this.candidate = undefined;
      this.kernelMessage = '';
    } catch (err) {
      const message = (err as Error).message;
      this.kernelMessage = /^内核/.test(message) ? message : '更新失败，请检查网络和可用空间';
    } finally {
      this.importing = false;
    }
  }

  private async importKernel(): Promise<void> {
    if (this.kernelChecking) return;
    this.candidate = undefined;
    this.kernelMessage = '';
    if (this.importing || DshKernelImport.busy) return;
    this.importing = true;
    this.kernelStatus = '请选择受信任的 .ptk 内核包，校验并解压需要一些时间';
    try {
      await DshKernelImport.pick(this.getUIContext().getHostContext() as common.UIAbilityContext);
      this.pendingKernel = DshKernelImport.pending;
      this.kernelStatus = DshKernelImport.notice;
    } catch (error) {
      const message = (error as Error).message;
      this.kernelStatus = /^(内核|格式|旧缓存)/.test(message) ? message : '无法导入，请检查文件格式、签名和可用空间';
    } finally {
      this.importing = false;
    }
  }
  @State private legalOpen: boolean = false;
  @State private legalTitle: string = '';
  @State private legalBody: string = '';
  @State private legalScale: number = 0.8;
  @State private legalOpacity: number = 0;
  @State private legalMaskOpacity: number = 0;
  private scroller: Scroller = new Scroller();

  /**
   * Shift a centered dialog card up just enough to clear the soft keyboard.
   * The content cover is not resized by the keyboard-avoid mode, so the card
   * has to offset itself from the measured keyboard top.
   */
  private dialogKeyboardShift(): number {
    if (this.keyboardTopPixels <= 0 || this.viewportHeight <= 0 || this.dialogCardHeight <= 0) return 0;
    const keyboardTop = this.getUIContext().px2vp(this.keyboardTopPixels);
    if (keyboardTop >= this.viewportHeight - 1) return 0;
    const cardBottom = (this.viewportHeight + this.dialogCardHeight) / 2 + 12;
    return Math.min(0, keyboardTop - cardBottom);
  }

  aboutToAppear(): void {
    PureTalkUiHost.dismissSettingsEditor = (): boolean => {
      if (!this.dialogOpen || this.busy) return this.dialogOpen;
      this.closeEditor();
      return true;
    };
    if (this.section === 'kernel') {
      DshKernelUpdate.automatic(this.getUIContext().getHostContext() as common.UIAbilityContext)
        .then((enabled: boolean) => { this.automaticKernel = enabled; }).catch(() => {});
    } else if (this.section === 'about') {
      try {
        this.appVersion = bundleManager.getBundleInfoForSelfSync(
          bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT).versionName;
      } catch (_) {
        this.appVersion = '';
      }
    } else if (this.section !== '') {
      this.load();
    }
  }

  private kernelVersionLabel(): string {
    return DshKernelImport.running.version + (DshKernelImport.running.hash === DSH_SHA256 ? ' · 内置' : ' · 已导入');
  }

  aboutToDisappear(): void {
    PureTalkUiHost.dismissSettingsEditor = undefined;
    this.apiKey = '';
  }

  private title(): string {
    return sections.find((section: SettingRow) => section.id === this.section)?.title ?? '设置';
  }

  private value(namespace: string): Record<string, Object> {
    if (namespace === 'local') return this.nativeValues;
    return jsonObject(asRecord(this.namespaces[namespace] ?? null), 'value');
  }

  private selectChoices(value: Object, key: string, labelKey: string): Record<string, string> {
    const choices: Record<string, string> = {};
    const entries = Array.isArray(value) ? value as Object[] : [];
    entries.forEach((entry: Object) => {
      const row = asRecord(entry);
      const id = jsonString(row, key);
      if (id.length && !jsonString(row, 'broken')) choices[id] = jsonString(row, labelKey, id);
    });
    return choices;
  }

  private async load(): Promise<void> {
    this.busy = true;
    this.status = '';
    try {
      if (this.section === 'appearance') {
        const local = await PureTalkPreferences.read().catch(() => defaultChatPreferences());
        this.nativeValues = mapOf(['theme', 'workSteps', 'busySend', 'usage'],
          [local.theme, local.workSteps, local.busySend, local.usage]);
        this.fields = LOCAL_FIELDS;
      }
      if (this.section === 'plugins') {
        const inventory = await PureTalkLocalApi.call(this.endpoint, 'pluginInventory.list');
        const groups: PluginGroup[] = ((inventory['agentPresets'] as Object[]) ?? []).map((entry: Object): PluginGroup => {
          const group = asRecord(entry);
          const id = jsonString(group, 'id');
          return { id: id, label: presetLabel(id) + (jsonBool(group, 'isDefault') ? '（默认）' : ''),
            rows: this.toPluginRows(group['rows']) };
        });
        this.activePluginGroup = Math.max(0, groups.findIndex((group: PluginGroup) => group.label.endsWith('（默认）')));
        groups.push({ id: 'host', label: '内核全局插件', rows: this.toPluginRows(inventory['entries']) });
        this.pluginGroups = groups;
        return;
      }
      const snapshot = await PureTalkLocalApi.call(this.endpoint, 'settings.describe');
      const namespaces: Record<string, Object> = {};
      (snapshot['namespaces'] as Object[]).forEach((entry: Object) => {
        const row = asRecord(entry);
        namespaces[jsonString(row, 'ns')] = row;
      });
      this.namespaces = namespaces;
      switch (this.section) {
        case 'appearance':
          this.fields = [
            ...LOCAL_FIELDS,
            new Field('ui-theme', 'fontSize', '正文字号', 10, 22),
            new Field('ui-theme', 'codeFontSize', '代码字号', 10, 16),
          ];
          break;
        case 'agents': {
          const presets = await PureTalkLocalApi.call(this.endpoint, 'agentPreset.list');
          this.fields = [
            new Field('agent-preset-registry', 'selectedDefault', '新会话默认预设', 0, 0,
              this.presetChoices(presets['presets'])),
            new Field('agent-loop', 'maxParallelToolCalls', '并行工具调用上限'),
            new Field('subagent', 'maxActiveSubagents', '同时运行的子智能体上限'),
            new Field('subagent', 'maxDepth', '子智能体嵌套深度', 0),
          ];
          break;
        }
        case 'web': {
          const providers = await PureTalkLocalApi.call(this.endpoint, 'web.listProviders');
          const search = this.selectChoices(providers['search'], 'id', 'title');
          const fetch = this.selectChoices(providers['fetch'], 'id', 'title');
          this.fields = [
            new Field('web-deepseek-api', 'count', '每次搜索结果数', 1, 50),
            new Field('web-deepseek-api', 'searchRequestsPerSecond', '每秒搜索请求上限'),
            new Field('web-deepseek-api', 'sendOriginalQuestion', '搜索时附带原始问题', 0, 0, BOOL_OPTIONS),
            new Field('web-deepseek-api', 'searchBilling', '官方搜索计费', 0, 0, BILLING_OPTIONS),
            new Field('web-deepseek-api', 'fetchBilling', '官方网页读取计费', 0, 0, BILLING_OPTIONS),
          ];
          if (Object.keys(fetch).length > 0) this.fields = [new Field('web', 'fetchProvider', '网页读取服务商', 0, 0, fetch), ...this.fields];
          if (Object.keys(search).length > 0) this.fields = [new Field('web', 'searchProvider', '搜索服务商', 0, 0, search), ...this.fields];
          break;
        }
        case 'models':
          await this.readProviderStatus();
          this.fields = [
            new Field('llm-deepseek', 'maxTokens', '官方服务最大输出 Token'),
            new Field('llm-deepseek', 'defaultContextWindow', '官方服务默认上下文窗口'),
            new Field('llm-deepseek', 'streamIdleTimeoutMs', '官方服务流式空闲超时（毫秒）'),
            new Field('llm-deepseek', 'maxRequestFilesBytes', '官方服务每次请求文件上限（字节）'),
            new Field('llm-deepseek', 'maxInlineRequestImageBytes', '官方服务内联图片上限（字节）'),
            new Field('llm-deepseek', 'maxImagesPerRequest', '官方服务每次请求图片数'),
            new Field('llm-deepseek', 'modelsTimeoutMs', '官方服务读取模型超时（毫秒）'),
          ];
          break;
      }
      this.fields = this.fields.filter((field: Field) => (field.namespace === 'local' || this.namespaces[field.namespace] !== undefined) &&
        (field.max > 0 || Object.keys(field.choices).length > 0));
    } catch (_) {
      this.status = '无法读取设置，请重试。';
    } finally {
      this.busy = false;
    }
  }

  private presetChoices(value: Object): Record<string, string> {
    const choices = this.selectChoices(value, 'id', 'name');
    Object.keys(choices).forEach((id: string) => {
      if (presetLabel(id) !== id) choices[id] = presetLabel(id);
    });
    return choices;
  }

  private toPluginRows(value: Object | undefined): PluginRow[] {
    return ((value as Object[]) ?? []).map((entry: Object, index: number): PluginRow => {
      const row = asRecord(entry);
      const moduleName = jsonString(row, 'moduleName');
      const metadata = jsonObject(row, 'meta');
      const phase = jsonString(row, 'fiberPhase');
      const entryId = jsonString(row, 'entryId');
      const enabled = jsonBool(row, 'enabled') || row['enabled'] === 'conditional';
      const status = row['enabled'] === 'conditional' ? '按会话条件启用' : !jsonBool(row, 'enabled') ? '已停用' :
        phase === 'active' ? '运行中' : phase === 'failed' ? '加载失败' : phase === 'pending' ? '等待依赖' : '已启用';
      return { id: (entryId.length > 0 ? entryId : moduleName) + ':' + index,
        title: localizedPluginText(metadata, 'title') || moduleName, moduleName: moduleName, phase: status,
        description: localizedPluginText(metadata, 'description'),
        entryId: entryId, enabled: enabled, togglable: entryId.length > 0 };
    });
  }

  private async togglePlugin(plugin: PluginRow, enabled: boolean): Promise<void> {
    if (!plugin.entryId) return;
    try {
      await PureTalkLocalApi.call(this.endpoint, 'pluginInventory.setEnabled',
        mapOf(['id', 'enabled'], [plugin.entryId, enabled]));
      this.pluginError = '';
    } catch (err) {
      this.pluginError = '插件状态切换失败：' + JSON.stringify(err);
      console.error('plugin toggle failed: ' + JSON.stringify(err));
    }
    await this.load();
  }

  private matchingPlugins(): PluginRow[] {
    const term = this.query.trim().toLowerCase();
    return (this.pluginGroups[this.activePluginGroup]?.rows ?? []).filter((row: PluginRow) =>
      `${row.title} ${row.moduleName} ${row.description}`.toLowerCase().includes(term));
  }

  private async patch(namespace: string, patch: Record<string, Object>): Promise<void> {
    const row = asRecord(this.namespaces[namespace] ?? null);
    const revision = jsonNumber(row, 'revision', -1);
    if (revision < 0) throw new Error('尚未读取设置版本');
    const updated = await PureTalkLocalApi.call(this.endpoint, 'settings.update',
      mapOf(['ns', 'expectedRevision', 'patch'], [namespace, revision, patch]));
    const next: Record<string, Object> = {};
    Object.keys(this.namespaces).forEach((key: string) => { next[key] = this.namespaces[key]; });
    next[namespace] = updated;
    this.namespaces = next;
    PureTalkShellBridge.send('reloadSettings');
  }

  private fieldValue(field: Field): string {
    const raw = jsonString(this.value(field.namespace), field.key);
    return field.choices[raw] ?? raw;
  }

  private edit(field: Field): void {
    if (this.busy) return;
    this.form = '';
    this.selectingModel = false;
    this.draft = jsonString(this.value(field.namespace), field.key);
    this.status = '';
    this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseOut }, (): void => {
      this.editing = field;
    });
    this.dialogOpen = true;
  }

  private closeEditor(): void {
    this.getUIContext().animateTo({ duration: 150, curve: Curve.EaseIn }, (): void => {
      this.editing = undefined;
    });
    this.dialogOpen = false;
    this.apiKey = '';
    this.form = '';
    this.selectingModel = false;
  }

  private async saveField(): Promise<void> {
    if (this.busy || !this.editing) return;
    const field = this.editing;
    const choices = Object.keys(field.choices);
    let value: Object = this.draft;
    if (choices.length > 0 && !choices.includes(this.draft)) {
      this.status = '请选择一个值。';
      return;
    }
    if (choices.length === 0) {
      const number = Number(this.draft.trim());
      if (!/^\d+$/.test(this.draft.trim()) || !Number.isInteger(number) || number < field.min || number > field.max) {
        this.status = '请输入范围内的整数。';
        return;
      }
      value = number;
    } else if (field.key === 'sendOriginalQuestion') {
      value = this.draft === 'true';
    }
    this.busy = true;
    try {
      if (field.namespace === 'local') {
        const local = await PureTalkPreferences.save(field.key, this.draft);
        this.nativeValues = mapOf(['theme', 'workSteps', 'busySend', 'usage'],
          [local.theme, local.workSteps, local.busySend, local.usage]);
        PureTalkUiHost.preferencesChanged?.(local);
      } else {
        await this.patch(field.namespace, mapOf([field.key], [value]));
      }
      this.editing = undefined;
      this.dialogOpen = false;
      this.status = '已保存';
    } catch (_) {
      this.status = '无法保存设置，重新读取后再试。';
    } finally {
      this.busy = false;
    }
  }

  private async loadModels(): Promise<void> {
    if (this.busy) return;
    this.editing = undefined;
    this.form = '';
    this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseOut }, (): void => {
      this.selectingModel = true;
    });
    this.dialogOpen = true;
    this.busy = true;
    this.status = '';
    try {
      const catalog = await PureTalkLocalApi.call(this.endpoint, 'session.models');
      const models: ModelChoice[] = [];
      (catalog['groups'] as Object[]).forEach((groupEntry: Object) => {
        const group = asRecord(groupEntry);
        const provider = jsonString(group, 'id');
        (group['models'] as Object[]).forEach((entry: Object) => {
          const model = asRecord(entry);
          const id = jsonString(model, 'id');
          models.push({ id: id, provider: provider, label: jsonString(model, 'name', id),
            providerLabel: jsonString(group, 'name', provider) });
        });
      });
      this.models = models;
    } catch (_) {
      this.status = '无法读取模型列表。';
    } finally {
      this.busy = false;
    }
  }

  private async setModel(model: ModelChoice): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    try {
      await this.patch('agent-default-model', mapOf(['provider', 'model'], [model.provider, model.id]));
      this.selectingModel = false;
      this.dialogOpen = false;
      this.status = '默认模型已更新';
    } catch (_) {
      this.status = '无法保存默认模型。';
    } finally {
      this.busy = false;
    }
  }

  private beginForm(name: string): void {
    this.editing = undefined;
    this.selectingModel = false;
    this.apiKey = '';
    this.status = '';
    this.getUIContext().animateTo({ duration: 180, curve: Curve.EaseOut }, (): void => {
      this.form = name;
    });
    this.dialogOpen = true;
  }

  private providerRef(id: string): string {
    if (id === 'official') return jsonString(this.value('llm-deepseek'), 'apiKeyEnv', 'DEEPSEEK_API_KEY');
    return jsonString(jsonObject(jsonObject(this.value('llm-pi-ai'), 'providers'), id), 'apiKeyEnv');
  }

  private credentialLabel(id: string): string {
    const ref = this.providerRef(id);
    if (!ref) return '未配置凭据';
    if (this.providerConfigured[ref] === undefined) return '查看配置';
    return jsonBool(jsonObject(this.providerConfigured, ref), 'configured') ? '已配置凭据' : '未配置凭据';
  }

  private async readProviderStatus(): Promise<void> {
    const refs = [this.providerRef('official'),
      ...Object.keys(jsonObject(this.value('llm-pi-ai'), 'providers')).map((id: string) => this.providerRef(id))]
      .filter((ref: string) => ref.length > 0);
    if (refs.length === 0) return;
    try {
      const result = await PureTalkLocalApi.call(this.endpoint, 'credentials.describe', mapOf(['refs'], [refs]));
      this.providerConfigured = jsonObject(result, 'credentials');
    } catch (_) {
      this.providerConfigured = {};
    }
  }

  private editProvider(id: string): void {
    if (this.busy) return;
    this.providerId = id;
    const current = jsonObject(jsonObject(this.value('llm-pi-ai'), 'providers'), id);
    this.providerName = jsonString(current, 'displayName', id);
    this.providerUrl = jsonString(current, 'baseURL');
    this.modelId = ((current['models'] as Object[]) ?? []).map((row: Object) => jsonString(asRecord(row), 'id'))
      .filter((value: string) => value.length > 0).join(', ');
    const entries = (current['models'] as Object[]) ?? [];
    this.providerImages = entries.length > 0 && entries.every((item: Object): boolean =>
      ((asRecord(item)['input'] as string[]) ?? []).includes('image'));
    this.providerImagesEdited = false;
    this.beginForm('custom');
  }

  private newProvider(): void {
    if (this.busy) return;
    this.providerId = '';
    this.providerName = '';
    this.providerUrl = '';
    this.modelId = '';
    this.providerImages = false;
    this.providerImagesEdited = false;
    this.beginForm('custom');
  }

  private async testConnection(): Promise<void> {
    if (this.busy || (this.form !== 'custom' && this.form !== 'official')) return;
    const form = this.form;
    const official = form === 'official';
    const address = official ? 'https://api.deepseek.com/anthropic' : this.providerUrl.trim().replace(/\/+$/, '');
    const key = this.apiKey.trim();
    const provider = this.providerId;
    const ids = Array.from(new Set(this.modelId.split(/[,，\n]/).map((id: string) => id.trim())
      .filter((id: string) => id.length > 0)));
    if (!ids.length || !/^https:\/\/[A-Za-z0-9.-]+(?::[0-9]{1,5})?(?:\/[^\s?#]*)?$/i.test(address) || /[@\\]/.test(address)) {
      this.status = '请填写有效的 HTTPS API 地址和模型 ID';
      return;
    }
    const labels: Record<string, string> = {
      'key': '请输入有效的 API Key', 'auth': '鉴权失败，请检查密钥和访问权限',
      'model': '模型不可用，请检查模型 ID 或权限', 'network': '网络连接失败或超时',
      'address': '接口地址不存在，请检查 API 地址', 'quota': '请求受限，请检查额度或稍后再试',
      'service': '服务商暂时不可用', 'invalid': '请求或返回格式不兼容，请核对接口'
    };
    this.busy = true;
    try {
      for (const model of ids) {
        this.status = '正在测试 ' + model;
        const result = await PureTalkLocalApi.call(this.endpoint, 'provider.test',
          mapOf(['address', 'key', 'model', 'provider', 'official'], [address, key, model, provider, official]));
        if (!this.dialogOpen || this.providerId !== provider || this.form !== form) return;
        const code = jsonString(result, 'status');
        if (code !== 'ok') {
          this.status = model + ' · ' + (labels[code] || '无法完成测试');
          return;
        }
      }
      this.status = ids.length === 1 ? ids[0] + ' · 连接成功' : ids.length + ' 个模型均连接成功';
    } catch (_) {
      this.status = '本机服务连接失败，请稍后重试';
    } finally {
      this.busy = false;
    }
  }

  private async saveProvider(): Promise<void> {
    if (this.busy) return;
    const official = this.form === 'official';
    const name = this.providerName.trim();
    const address = this.providerUrl.trim().replace(/\/+$/, '');
    const modelIds = Array.from(new Set(this.modelId.split(/[,，\n]/).map((id: string) => id.trim())
      .filter((id: string) => id.length > 0)));
    const key = this.apiKey.trim();
    const existing = jsonObject(this.value('llm-pi-ai'), 'providers');
    const current = jsonObject(existing, this.providerId);
    const keepKey = !official && !!this.providerRef(this.providerId) && address === jsonString(current, 'baseURL');
    if ((key ? !/^[!-~]+$/.test(key) : !keepKey) || (!official && (!name || modelIds.length === 0 ||
      !/^https:\/\/[A-Za-z0-9.-]+(?::[0-9]{1,5})?(?:\/[^\s?#]*)?$/i.test(address) || /[@\\]/.test(address)))) {
      this.status = official ? '请输入有效的 API Key。' : '请填写服务商名称、HTTPS API 地址、模型 ID 和 API Key。';
      return;
    }
    const suffix = Date.now().toString(36) + Math.floor(Math.random() * 65536).toString(16);
    const ref = official ? this.providerRef('official') :
      keepKey ? this.providerRef(this.providerId) : `PURETALK_PROVIDER_${suffix.toUpperCase()}`;
    this.busy = true;
    try {
      if (key) await PureTalkLocalApi.call(this.endpoint, 'credentials.set', mapOf(['ref', 'value'], [ref, key]));
      if (!official) {
        const providers: Record<string, Object> = {};
        Object.keys(existing).forEach((id: string) => { providers[id] = existing[id]; });
        const edited: Record<string, Object> = {};
        Object.keys(current).forEach((field: string) => { edited[field] = current[field]; });
        const previousModels = (current['models'] as Object[]) ?? [];
        edited['displayName'] = name;
        edited['api'] = jsonString(current, 'api', 'openai-completions');
        edited['baseURL'] = address;
        edited['apiKeyEnv'] = ref;
        edited['models'] = modelIds.map((id: string): Record<string, Object> => {
          const previous = asRecord(previousModels.find((row: Object) => jsonString(asRecord(row), 'id') === id) ?? null);
          const updated = mapOf(['id'], [id]);
          Object.keys(previous).forEach((key: string) => { updated[key] = previous[key]; });
          if (this.providerImagesEdited || (!previous['id'] && this.providerImages)) {
            updated['input'] = this.providerImages ? ['text', 'image'] : ['text'];
          }
          return updated;
        });
        providers[this.providerId || `puretalk-${suffix}`] = edited;
        await this.patch('llm-pi-ai', mapOf(['providers'], [providers]));
      } else {
        PureTalkShellBridge.send('reloadSettings');
      }
      this.dialogOpen = false;
      this.form = '';
      this.apiKey = '';
      this.providerName = '';
      this.providerUrl = '';
      this.modelId = '';
      await this.readProviderStatus();
      this.status = official ? '已保存 API Key' : '已添加服务商，可在对话中选择模型';
    } catch (_) {
      this.status = '无法保存服务商设置，请重新读取后重试。';
    } finally {
      this.busy = false;
    }
  }

  @Builder row(title: string, subtitle: string, value: string, action: () => void) {
    HdsListItemCard({
      textItem: { primaryText: { text: title }, secondaryText: subtitle.length > 0 ? { text: subtitle } : undefined },
      suffixItem: new SuffixTextAndArrow({ text: value }),
      onClick: action,
      cardHeight: subtitle.length > 0 ? 68 : 56
    })
      .width('100%')
  }

  @Builder private editorDialog(field: Field) {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .transition(TransitionEffect.OPACITY)
        .onClick((): void => { this.closeEditor(); })
      Column({ space: 14 }) {
        Row() {
          Text(field.label).fontSize(20).fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.puretalk_text')).layoutWeight(1)
          SymbolGlyph($r('sys.symbol.xmark')).fontSize(18).fontColor([$r('app.color.puretalk_secondary')])
            .width(36)
            .height(36)
            .onClick((): void => { this.closeEditor(); })
        }
        .width('100%')
        if (Object.keys(field.choices).length > 0) {
          ForEach(Object.keys(field.choices), (key: string) => {
            HdsListItemCard({
              textItem: { primaryText: { text: field.choices[key] } },
              suffixItem: new SuffixText({ text: this.draft === key ? '已选择' : '' }),
              onClick: (): void => { this.draft = key; }
            }).width('100%')
          }, (key: string) => key)
        } else if (field.max > field.min && field.max - field.min <= 1000) {
          Column({ space: 10 }) {
            Text(this.draft).fontSize(34).fontWeight(FontWeight.Bold).fontColor($r('app.color.puretalk_text'))
            Slider({ value: Number(this.draft) || field.min, min: field.min, max: field.max, step: 1, style: SliderStyle.OutSet })
              .width('100%')
              .showSteps(true)
              .blockColor($r('app.color.puretalk_card'))
              .selectedColor('#4D6BFE')
              .onChange((value: number) => { this.draft = Math.round(value).toString(); })
            Row() {
              Text(`${field.min}`).fontSize(12).fontColor($r('app.color.puretalk_secondary'))
              Blank()
              Text(`${field.max}`).fontSize(12).fontColor($r('app.color.puretalk_secondary'))
            }
            .width('100%')
          }
          .width('100%')
          .padding(14)
          .borderRadius(18)
          .backgroundColor($r('app.color.puretalk_page_bg'))
        } else {
          TextInput({ text: this.draft, placeholder: '请输入整数' })
            .type(InputType.Number)
            .height(48)
            .fontSize(16)
            .backgroundColor($r('app.color.puretalk_page_bg'))
            .borderRadius(14)
            .onChange((value: string) => { this.draft = value; })
        }
        if (this.status.length > 0) {
          Text(this.status).fontSize(13).fontColor($r('app.color.puretalk_secondary')).width('100%')
        }
        Row({ space: 12 }) {
          Button('取消')
            .layoutWeight(1)
            .buttonStyle(ButtonStyleMode.NORMAL)
            .controlSize(ControlSize.NORMAL)
            .fontColor($r('app.color.puretalk_text'))
            .onClick((): void => { this.closeEditor(); })
          Button('保存')
            .layoutWeight(1)
            .buttonStyle(ButtonStyleMode.EMPHASIZED)
            .controlSize(ControlSize.NORMAL)
            .enabled(!this.busy)
            .onClick((): void => { this.saveField(); })
        }
        .width('100%')
      }
      .width('90%')
      .constraintSize({ maxWidth: 520 })
      .padding(24)
      .backgroundColor($r('app.color.puretalk_card'))
      .borderRadius(32)
      .border({ width: 0.5, color: '#4DFFFFFF' })
      .shadow({ radius: 28, color: '#66000000', offsetY: 10 })
      .transition(TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: -20 })))
    }
    .width('100%')
    .height('100%')
  }

  @Builder private providerDialog() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .backdropBlur(20)
        .transition(TransitionEffect.OPACITY)
        .onClick((): void => { this.form = ''; this.apiKey = ''; this.dialogOpen = false; })
      Column({ space: 14 }) {
        Row() {
          Text(this.form === 'official' ? 'DeepSeek 官方服务' : this.providerId ? '编辑服务商' : '添加自定义服务商')
            .fontSize(20).fontWeight(FontWeight.Bold).fontColor(Color.White).layoutWeight(1)
          SymbolGlyph($r('sys.symbol.xmark')).fontSize(18).fontColor(['#99FFFFFF'])
            .width(36)
            .height(36)
            .onClick((): void => { this.form = ''; this.apiKey = ''; this.dialogOpen = false; })
        }
        .width('100%')
        if (this.form === 'custom') {
          TextInput({ text: this.providerName, placeholder: '服务商名称' })
            .height(46).fontSize(15).fontColor(Color.White).placeholderColor('#66FFFFFF')
            .backgroundColor('#1AFFFFFF').borderRadius(16)
            .onChange((value: string) => { this.providerName = value; })
          TextInput({ text: this.providerUrl, placeholder: 'HTTPS API 地址，例如 https://example.com/v1' })
            .enabled(!this.busy)
            .type(InputType.URL).height(46).fontSize(15).fontColor(Color.White).placeholderColor('#66FFFFFF')
            .backgroundColor('#1AFFFFFF').borderRadius(16)
            .onChange((value: string) => { this.providerUrl = value; this.status = ''; })
          TextInput({ text: this.modelId, placeholder: '模型 ID，多个用逗号分隔' })
            .enabled(!this.busy)
            .height(46).fontSize(15).fontColor(Color.White).placeholderColor('#66FFFFFF')
            .backgroundColor('#1AFFFFFF').borderRadius(16)
            .onChange((value: string) => { this.modelId = value; this.status = ''; })
          Row({ space: 8 }) {
            Text('这些模型支持图片输入').fontSize(14).layoutWeight(1).fontColor(Color.White)
            Toggle({ type: ToggleType.Switch, isOn: this.providerImages })
              .onChange((value: boolean): void => { this.providerImages = value; this.providerImagesEdited = true; })
          }.width('100%')
        }
        if (this.form === 'official') {
          TextInput({ text: this.modelId, placeholder: '测试用模型 ID，不改变默认模型' })
            .enabled(!this.busy).height(46).fontSize(15).fontColor(Color.White).placeholderColor('#99FFFFFF')
            .backgroundColor('#1AFFFFFF').borderRadius(16)
            .onChange((value: string) => { this.modelId = value; this.status = ''; })
        }
        TextInput({ text: this.apiKey, placeholder: this.form === 'official' ? '测试时留空使用已保存的 API Key' : this.form === 'custom' && this.providerId ?
          'API Key，地址不变可留空' : 'API Key' })
          .type(InputType.Password).height(46).fontSize(15).fontColor(Color.White).placeholderColor('#66FFFFFF')
          .backgroundColor('#1AFFFFFF').borderRadius(16)
          .enabled(!this.busy)
          .onChange((value: string) => { this.apiKey = value; this.status = ''; })
        if (this.form === 'custom' || this.form === 'official') {
          Button('测试连接', { buttonStyle: ButtonStyleMode.NORMAL }).width('100%').enabled(!this.busy)
            .onClick((): void => { this.testConnection(); })
        }
        if (this.status.length > 0) {
          Text(this.status).fontSize(13).fontColor('#99FFFFFF').width('100%')
        }
        Row({ space: 12 }) {
          Button('取消')
            .layoutWeight(1)
            .height(40)
            .borderRadius(20)
            .buttonStyle(ButtonStyleMode.NORMAL)
            .fontColor('#D9FFFFFF')
            .backgroundColor('#1AFFFFFF')
            .stateStyles({
              pressed: { .scale({ x: 0.95, y: 0.95 }) },
              normal: { .scale({ x: 1, y: 1 }) }
            })
            .onClick((): void => { this.form = ''; this.apiKey = ''; this.dialogOpen = false; })
          Button('保存')
            .layoutWeight(1)
            .height(40)
            .borderRadius(20)
            .buttonStyle(ButtonStyleMode.EMPHASIZED)
            .backgroundColor('#4D6BFE')
            .stateStyles({
              pressed: { .scale({ x: 0.95, y: 0.95 }) },
              normal: { .scale({ x: 1, y: 1 }) }
            })
            .enabled(!this.busy)
            .onClick((): void => { this.saveProvider(); })
        }
        .width('100%')
      }
      .width('90%')
      .constraintSize({ maxWidth: 520 })
      .padding(24)
      .backgroundColor('#8017191E')
      .backdropBlur(20)
      .borderRadius(32)
      .border({ width: 0.5, color: '#4DFFFFFF' })
      .shadow({ radius: 28, color: '#66000000', offsetY: 10 })
      .onAreaChange((_oldArea: Area, area: Area): void => {
        const height = Number(area.height);
        if (Number.isFinite(height) && height > 0) this.dialogCardHeight = height;
      })
      .translate({ y: this.dialogKeyboardShift() })
      .transition(TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: -20 })))
    }
    .width('100%')
    .height('100%')
  }

  @Builder private modelDialog() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .backdropBlur(20)
        .transition(TransitionEffect.OPACITY)
        .onClick((): void => { this.selectingModel = false; this.dialogOpen = false; })
      Column({ space: 12 }) {
        Row() {
          Text('新会话默认模型').fontSize(20).fontWeight(FontWeight.Bold)
            .fontColor(Color.White).layoutWeight(1)
          SymbolGlyph($r('sys.symbol.xmark')).fontSize(18).fontColor(['#99FFFFFF'])
            .width(36)
            .height(36)
            .onClick((): void => { this.selectingModel = false; this.dialogOpen = false; })
        }
        .width('100%')
        if (this.busy) {
          LoadingProgress().width(26).height(26).margin({ top: 16 })
        }
        Scroll() {
          Column({ space: 8 }) {
            ForEach(this.models, (model: ModelChoice) => {
              Row({ space: 8 }) {
                Column({ space: 2 }) {
                  Text(model.label).fontSize(15).fontColor(Color.White).maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  if (model.providerLabel.length > 0) {
                    Text(model.providerLabel).fontSize(12).fontColor('#99FFFFFF').maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                  }
                }.layoutWeight(1).alignItems(HorizontalAlign.Start)
                SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(16).fontColor(['#66FFFFFF'])
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 12, bottom: 12 })
              .borderRadius(14)
              .backgroundColor('#1AFFFFFF')
              .onClick((): void => { this.setModel(model); })
            }, (model: ModelChoice) => model.provider + ':' + model.id)
            if (this.models.length === 0 && !this.busy) {
              Text(this.status.length > 0 ? this.status : '暂无可用模型')
                .fontSize(13).fontColor('#99FFFFFF').padding(16)
            }
          }
          .width('100%')
        }
        .constraintSize({ maxHeight: 420 })
        .width('100%')
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
      .width('90%')
      .constraintSize({ maxWidth: 520 })
      .padding(24)
      .backgroundColor('#8017191E')
      .backdropBlur(20)
      .borderRadius(32)
      .border({ width: 0.5, color: '#4DFFFFFF' })
      .shadow({ radius: 28, color: '#66000000', offsetY: 10 })
      .transition(TransitionEffect.OPACITY.combine(TransitionEffect.translate({ y: -20 })))
    }
    .width('100%')
    .height('100%')
  }

  private dialogTop(): number {
    return this.getUIContext().px2vp(this.statusPixels) + 8;
  }

  private editingTitle(): string {
    return this.editing === undefined ? '' : this.editing.label;
  }

  private editingRows(): SettingsChoiceRow[] {
    if (this.editing === undefined) return [];
    const choices = this.editing.choices;
    return Object.keys(choices).map((key: string): SettingsChoiceRow => {
      return { key: key, label: choices[key] };
    });
  }

  private editingMin(): number {
    return this.editing === undefined ? 0 : this.editing.min;
  }

  private editingMax(): number {
    return this.editing === undefined ? 0 : this.editing.max;
  }

  /** Page-level cover content: the editor card at the very top of the screen. */
  @Builder private dialogCardCover() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .backdropBlur(20)
        .opacity(this.coverMaskOpacity)
        .onClick((): void => { this.closeEditor(); })
      if (this.editing !== undefined) {
        Column() {
          SettingsEditorCard({
            title: this.editingTitle(),
            rows: this.editingRows(),
            min: this.editingMin(),
            max: this.editingMax(),
            initial: this.draft,
            busy: this.busy,
            status: this.status,
            onCancel: (): void => { this.closeEditor(); },
            onCommit: (value: string): void => {
              this.draft = value;
              this.saveField();
            }
          })
        }
        .width('100%')
        .padding({ left: 16, right: 16 })
        .onAreaChange((_oldArea: Area, area: Area): void => {
          const height = Number(area.height);
          if (Number.isFinite(height) && height > 0) this.dialogCardHeight = height;
        })
        .translate({ y: this.dialogKeyboardShift() })
      } else if (this.form.length > 0) {
        this.providerDialog()
      } else if (this.selectingModel) {
        this.modelDialog()
      }
    }
    .width('100%')
    .height('100%')
    .onAreaChange((_oldArea: Area, area: Area): void => {
      const height = Number(area.height);
      if (Number.isFinite(height) && height > 0) this.viewportHeight = height;
    })
    .onAppear((): void => {
      this.coverMaskOpacity = 0;
      setTimeout((): void => {
        this.getUIContext().animateTo({ duration: 200, curve: Curve.EaseOut }, (): void => {
          this.coverMaskOpacity = 1;
        });
      }, 16);
    })
  }

  @Builder private dialogCover() {
    if (this.editing !== undefined) {
      this.editorDialog(this.editing as Field)
    } else if (this.form.length > 0) {
      this.providerDialog()
    } else if (this.selectingModel) {
      this.modelDialog()
    }
  }

  private openLegal(title: string, body: string): void {
    this.legalTitle = title;
    this.legalBody = body;
    this.legalScale = 0.8;
    this.legalOpacity = 0;
    this.legalMaskOpacity = 0;
    this.legalOpen = true;
    setTimeout((): void => {
      this.getUIContext().animateTo({ curve: curves.springMotion(0.42, 0.9), duration: 220 }, (): void => {
        this.legalScale = 1;
        this.legalOpacity = 1;
        this.legalMaskOpacity = 1;
      });
    }, 16);
  }

  @Builder private legalCover() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .backdropBlur(20)
        .opacity(this.legalMaskOpacity)
        .onClick((): void => { this.legalOpen = false; })
      Column({ space: 14 }) {
        Row() {
          Text(this.legalTitle).fontSize(20).fontWeight(FontWeight.Bold)
            .fontColor(Color.White).layoutWeight(1)
          SymbolGlyph($r('sys.symbol.xmark')).fontSize(18)
            .fontColor(['#99FFFFFF'])
            .width(36).height(36)
            .onClick((): void => { this.legalOpen = false; })
        }.width('100%')
        Scroll() {
          Text(this.legalBody).fontSize(14).lineHeight(22)
            .fontColor('#E6FFFFFF').width('100%')
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        Button('关闭')
          .width('100%')
          .height(40)
          .borderRadius(20)
          .buttonStyle(ButtonStyleMode.EMPHASIZED)
          .backgroundColor('#4D6BFE')
          .stateStyles({
            pressed: { .scale({ x: 0.95, y: 0.95 }) },
            normal: { .scale({ x: 1, y: 1 }) }
          })
          .onClick((): void => { this.legalOpen = false; })
      }
      .width('90%')
      .constraintSize({ maxWidth: 680 })
      .height('78%')
      .padding(24)
      .borderRadius(32)
      .backgroundColor('#8017191E')
      .backdropBlur(20)
      .border({ width: 0.5, color: '#4DFFFFFF' })
      .shadow({ radius: 28, color: '#66000000', offsetY: 10 })
      .scale({ x: this.legalScale, y: this.legalScale })
      .opacity(this.legalOpacity)
    }
    .width('100%')
    .height('100%')
  }

  private openPluginDialog(plugin: PluginRow): void {
    this.pluginId = plugin.id;
    this.pluginTitle = plugin.title;
    this.pluginDesc = plugin.description;
    this.pluginModule = plugin.moduleName;
    this.pluginPhase = plugin.phase;
    this.pluginEnabled = plugin.enabled;
    this.pluginEntryId = plugin.entryId;
    this.pluginScale = 0.9;
    this.pluginOpacity = 0;
    this.pluginMaskOpacity = 0;
    this.pluginOpen = true;
    setTimeout((): void => {
      this.getUIContext().animateTo({ curve: curves.springMotion(0.42, 0.9), duration: 220 }, (): void => {
        this.pluginScale = 1;
        this.pluginOpacity = 1;
        this.pluginMaskOpacity = 1;
      });
    }, 16);
  }

  private closePluginDialog(): void {
    this.getUIContext().animateTo({ curve: Curve.EaseOut, duration: 120 }, (): void => {
      this.pluginScale = 0.92;
      this.pluginOpacity = 0;
      this.pluginMaskOpacity = 0;
    });
    setTimeout((): void => { this.pluginOpen = false; }, 130);
  }

  private async toggleSelectedPlugin(enabled: boolean): Promise<void> {
    this.pluginEnabled = enabled;
    this.pluginError = '';
    if (this.pluginEntryId.length === 0) return;
    try {
      await PureTalkLocalApi.call(this.endpoint, 'pluginInventory.setEnabled',
        mapOf(['id', 'enabled'], [this.pluginEntryId, enabled]));
    } catch (err) {
      this.pluginEnabled = !enabled;
      this.pluginError = '插件状态切换失败：' + JSON.stringify(err);
    }
    await this.load();
  }

  @Builder private pluginDialog() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .backdropBlur(20)
        .opacity(this.pluginMaskOpacity)
        .onClick((): void => { this.closePluginDialog(); })
      Column({ space: 14 }) {
        Row() {
          Text(this.pluginTitle).fontSize(20).fontWeight(FontWeight.Bold)
            .fontColor(Color.White).layoutWeight(1)
          SymbolGlyph($r('sys.symbol.xmark')).fontSize(18).fontColor(['#99FFFFFF'])
            .width(36).height(36)
            .onClick((): void => { this.closePluginDialog(); })
        }.width('100%')
        if (this.pluginDesc.length > 0) {
          Text(this.pluginDesc).fontSize(13).lineHeight(20).fontColor('#99FFFFFF').width('100%')
        }
        Text(this.pluginModule + ' · ' + this.pluginPhase).fontSize(12).fontColor('#66FFFFFF').width('100%')
        Row() {
          Text('启用插件').fontSize(15).fontColor(Color.White).layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.pluginEnabled })
            .selectedColor('#4D6BFE')
            .onChange((value: boolean): void => { this.toggleSelectedPlugin(value); })
        }
        .width('100%')
        .padding({ top: 6, bottom: 6 })
        if (this.pluginError.length > 0) {
          Text(this.pluginError).fontSize(12).fontColor('#FF8A80').width('100%')
        }
        Button('关闭')
          .width('100%')
          .height(40)
          .borderRadius(20)
          .buttonStyle(ButtonStyleMode.EMPHASIZED)
          .backgroundColor('#4D6BFE')
          .onClick((): void => { this.closePluginDialog(); })
      }
      .width('90%')
      .constraintSize({ maxWidth: 520 })
      .padding(24)
      .borderRadius(32)
      .backgroundColor('#8017191E')
      .backdropBlur(20)
      .border({ width: 0.5, color: '#4DFFFFFF' })
      .shadow({ radius: 28, color: '#66000000', offsetY: 10 })
      .scale({ x: this.pluginScale, y: this.pluginScale })
      .opacity(this.pluginOpacity)
    }
    .width('100%')
    .height('100%')
  }
  @Builder private pluginSheet() {
    Column({ space: 12 }) {
      Row() {
        Text(this.pluginTitle).fontSize(20).fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.puretalk_text')).layoutWeight(1)
        SymbolGlyph($r('sys.symbol.xmark')).fontSize(18)
          .fontColor([$r('app.color.puretalk_secondary')])
          .width(36).height(36)
          .onClick((): void => { this.pluginOpen = false; })
      }.width('100%')
      if (this.pluginDesc.length > 0) {
        Text(this.pluginDesc).fontSize(13).lineHeight(20)
          .fontColor($r('app.color.puretalk_secondary')).width('100%')
      }
      Text(this.pluginModule + ' · ' + this.pluginPhase)
        .fontSize(12).fontColor($r('app.color.puretalk_secondary')).width('100%')
      Row() {
        Text('启用插件').fontSize(15).fontColor($r('app.color.puretalk_text')).layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.pluginEnabled })
          .selectedColor('#4D6BFE')
          .onChange((value: boolean): void => { this.toggleSelectedPlugin(value); })
      }
      .width('100%')
      .padding({ top: 4, bottom: 4 })
      if (this.pluginError.length > 0) {
        Text(this.pluginError).fontSize(12).fontColor('#D9534F').width('100%')
      }
      Blank()
    }
    .width('100%')
    .height('100%')
    .padding({ left: 24, right: 24, top: 12, bottom: 24 })
  }
  @Builder private pluginsList() {
    List({ space: 8, scroller: this.scroller }) {
      ListItem() {
        Column({ space: 10 }) {
          Search({ value: this.query, placeholder: '搜索插件' }).height(44)
            .onChange((value: string) => { this.query = value; })
          if (this.pluginGroups.length) {
            Select(this.pluginGroups.map((group: PluginGroup): SelectOption => ({ value: group.label })))
              .selected(this.activePluginGroup).value(this.pluginGroups[this.activePluginGroup].label)
              .onSelect((index: number): void => { this.activePluginGroup = index; this.pluginDetails = ''; })
          }
          if (this.status.length > 0) {
            Text(this.status).fontSize(12).fontColor($r('app.color.puretalk_secondary')).width('100%')
          }
        }
        .width('100%')
        .constraintSize({ maxWidth: 680 })
      }
      ForEach(this.matchingPlugins(),
        (plugin: PluginRow) => {
          ListItem() {
            Row({ space: 10 }) {
              Column({ space: 3 }) {
                Text(plugin.title).fontSize(15).fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.puretalk_text')).width('100%')
                if (plugin.description.length > 0) {
                  Text(plugin.description).fontSize(12).fontColor($r('app.color.puretalk_secondary'))
                    .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
                }
                Text(plugin.moduleName + ' · ' + plugin.phase)
                  .fontSize(11).fontColor($r('app.color.puretalk_secondary')).width('100%')
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              Text(plugin.phase).fontSize(12).fontColor($r('app.color.puretalk_secondary'))
              SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(14)
                .fontColor([$r('app.color.puretalk_secondary')])
            }
            .width('100%')
            .constraintSize({ maxWidth: 680 })
            .padding({ left: 14, right: 14, top: 12, bottom: 12 })
            .borderRadius(18)
            .backgroundColor($r('app.color.puretalk_card'))
            .onClick((): void => { this.openPluginDialog(plugin); })
          }
        }, (plugin: PluginRow) => plugin.id + ':' + (plugin.enabled ? '1' : '0'))
    }
    .width('100%')
    .height('100%')
    .padding({ left: 16, right: 16 })
    .contentStartOffset(68 + this.getUIContext().px2vp(this.statusPixels))
    .contentEndOffset(20)
    .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
    .chainAnimation(true)
    .scrollBar(BarState.Off)
  }
  build() {
    HdsNavDestination() {
      Stack({ alignContent: Alignment.TopStart }) {
      if (this.section === 'plugins') {
        this.pluginsList()
      } else {
      Scroll(this.scroller) {
        Column({ space: 8 }) {
          if (this.section === 'about') {
            Image($r('app.media.puretalk_logo')).width(96).height(64).objectFit(ImageFit.Contain).margin({ top: 28 })
            Text('PureTalk Harness').fontSize(24).fontWeight(FontWeight.Bold)
            Text(this.appVersion.length > 0 ? `版本 ${this.appVersion}` : '版本信息')
              .fontSize(13).fontColor($r('app.color.puretalk_secondary'))
            Text('内核版本 ' + this.kernelVersionLabel())
              .fontSize(13).fontColor($r('app.color.puretalk_secondary'))
            Text('基于 DeepSeek Harness 二次开发，支持接入自有模型服务。会话与配置默认保存在设备本地。')
              .fontSize(15).lineHeight(23).padding(12)
            HdsListItemCard({
              textItem: { primaryText: { text: this.checkingUpdate ? '正在检查更新…' : '检查更新' },
                secondaryText: { text: this.marketStatus || '通过华为应用市场检查应用版本' } },
              suffixItem: new SuffixTextAndArrow({ text: '' }),
              onClick: (): void => { this.checkMarketUpdate(); }
            }).width('100%')
            HdsListItemCard({
              textItem: { primaryText: { text: '用户隐私政策' },
                secondaryText: { text: '数据处理、权限与本地存储说明' } },
              suffixItem: new SuffixTextAndArrow({ text: '' }),
              onClick: (): void => { this.openLegal('用户隐私政策', PRIVACY_POLICY_TEXT); }
            }).width('100%')
            HdsListItemCard({
              textItem: { primaryText: { text: '使用条款' },
                secondaryText: { text: '服务说明、责任与免责声明' } },
              suffixItem: new SuffixTextAndArrow({ text: '' }),
              onClick: (): void => { this.openLegal('使用条款', TERMS_OF_USE_TEXT); }
            }).width('100%')
            Column({ space: 2 }) {
              Text('重庆玲雨栖信息技术有限公司')
                .fontSize(13).fontColor($r('app.color.puretalk_secondary'))
                .textAlign(TextAlign.Center)
              Button('渝ICP备2026029371号', { buttonStyle: ButtonStyleMode.TEXTUAL })
                .fontSize(13).fontColor($r('app.color.puretalk_action')).constraintSize({ minHeight: 44 })
                .accessibilityText('渝ICP备2026029371号，打开工业和信息化部备案查询网站')
                .onClick((): void => { PureTalkUiHost.openConversationLink?.('https://beian.miit.gov.cn/'); })
              Text('© 2026 PureTalk Harness')
                .fontSize(12).fontColor($r('app.color.puretalk_secondary'))
            }.width('100%').padding({ top: 18, bottom: 16 })
          } else if (this.section === 'kernel') {
            Text('当前内核 ' + this.kernelVersionLabel())
              .width('100%').fontSize(14).fontColor($r('app.color.puretalk_secondary')).padding(12)
            HdsListItemCard({
              textItem: { primaryText: { text: this.kernelChecking ? '正在检查…' : '检查内核更新' },
                secondaryText: { text: this.pendingKernel ? '请先重启应用或取消待启用的内核' :
                  (this.kernelMessage || '从 GitHub 获取 PureTalk 鸿蒙适配包') } },
              suffixItem: new SuffixTextAndArrow({ text: '' }),
              onClick: (): void => { this.checkKernel(); }
            }).width('100%')
            HdsListItemCard({
              textItem: { primaryText: { text: '自动检查内核更新' },
                secondaryText: { text: '每天最多检查一次，下载前询问' } },
              suffixItem: new SuffixSwitch({
                isCheck: this.automaticKernel,
                accessibilityOptions: { accessibilityText: '自动检查内核更新' },
                onChange: (enabled: boolean): void => {
                  this.automaticKernel = enabled;
                  DshKernelUpdate.setAutomatic(this.getUIContext().getHostContext() as common.UIAbilityContext, enabled)
                    .catch(() => {
                      this.automaticKernel = !enabled;
                      this.kernelMessage = '自动检查设置保存失败';
                    });
                }
              })
            }).width('100%')
            if (this.candidate && !this.pendingKernel && !this.importing) {
              Row({ space: 10 }) {
                Button('取消', { buttonStyle: ButtonStyleMode.TEXTUAL }).onClick(() => {
                  this.candidate = undefined;
                  this.kernelMessage = '';
                })
                Button('下载并导入 · ' + (this.candidate.size / 1048576).toFixed(1) + ' MB')
                  .onClick(() => { this.downloadKernel(); })
              }.padding(8)
            }
            HdsListItemCard({
              textItem: { primaryText: { text: this.importing && !this.candidate ? '正在导入…' : '导入内核' },
                secondaryText: { text: '从本地选择已签名的内核包' } },
              suffixItem: new SuffixTextAndArrow({ text: '.ptk' }),
              onClick: (): void => { this.importKernel(); }
            }).width('100%')
            if (this.kernelStatus || this.pendingKernel) {
              Text((this.pendingKernel ? '待启用 ' + this.pendingKernel + '\n' : '') + this.kernelStatus)
                .width('100%').fontSize(13).fontColor($r('app.color.puretalk_secondary')).padding(10)
            }
            if (this.pendingKernel || DshKernelImport.running.hash !== DSH_SHA256) {
              Button('下次启动使用内置内核', { buttonStyle: ButtonStyleMode.TEXTUAL }).enabled(!this.importing)
                .onClick((): void => {
                  try {
                    DshKernelImport.restore(this.getUIContext().getHostContext() as common.UIAbilityContext);
                    this.pendingKernel = DshKernelImport.pending;
                    this.kernelStatus = DshKernelImport.notice;
                  } catch (_) {
                    this.kernelStatus = '恢复内置内核失败，请稍后重试';
                  }
                })
            }
          } else if (this.section === 'plugins') {
            Search({ value: this.query, placeholder: '搜索插件' }).height(44)
              .onChange((value: string) => { this.query = value; })
            if (this.pluginGroups.length) {
              Select(this.pluginGroups.map((group: PluginGroup): SelectOption => ({ value: group.label })))
                .selected(this.activePluginGroup).value(this.pluginGroups[this.activePluginGroup].label)
                .onSelect((index: number): void => { this.activePluginGroup = index; this.pluginDetails = ''; })
            }
            if (this.pluginError.length > 0) {
              Text(this.pluginError).fontSize(12).fontColor('#D9534F').width('100%')
            }
            if (this.status.length > 0) {
              Text(this.status).fontSize(12).fontColor($r('app.color.puretalk_secondary')).width('100%')
            }
            ForEach(this.matchingPlugins(),
              (plugin: PluginRow) => {
                Row({ space: 10 }) {
                  Column({ space: 3 }) {
                    Text(plugin.title).fontSize(15).fontWeight(FontWeight.Medium)
                      .fontColor($r('app.color.puretalk_text')).width('100%')
                    if (plugin.description.length > 0) {
                      Text(plugin.description).fontSize(12).fontColor($r('app.color.puretalk_secondary'))
                        .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
                    }
                    Text(plugin.moduleName + ' · ' + plugin.phase)
                      .fontSize(11).fontColor($r('app.color.puretalk_secondary')).width('100%')
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start)
                  Text(plugin.phase).fontSize(12).fontColor($r('app.color.puretalk_secondary'))
                  SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(14)
                    .fontColor([$r('app.color.puretalk_secondary')])
                }
                .width('100%')
                .padding({ left: 14, right: 14, top: 12, bottom: 12 })
                .borderRadius(18)
                .backgroundColor($r('app.color.puretalk_card'))
                .onClick((): void => { this.openPluginDialog(plugin); })

              }, (plugin: PluginRow) => plugin.id + ':' + (plugin.enabled ? '1' : '0'))
          } else {
            if (this.section === 'models') {
              this.row('DeepSeek 官方服务', this.credentialLabel('official'), '编辑',
                (): void => {
                  this.providerId = 'official';
                  this.modelId = jsonString(this.value('agent-default-model'), 'provider') === 'deepseek-official' ?
                    jsonString(this.value('agent-default-model'), 'model') : '';
                  this.beginForm('official');
                })
              ForEach(Object.keys(jsonObject(this.value('llm-pi-ai'), 'providers')), (id: string) => {
                this.row(jsonString(jsonObject(jsonObject(this.value('llm-pi-ai'), 'providers'), id), 'displayName', id),
                  this.credentialLabel(id), '编辑', (): void => { this.editProvider(id); })
              }, (id: string) => id)
              this.row('添加自定义服务商', '兼容 Chat Completions 的接口', '', (): void => { this.newProvider(); })
              this.row('新会话默认模型', '', jsonString(this.value('agent-default-model'), 'model'),
                (): void => { this.loadModels(); })
            }
            ForEach(this.fields, (field: Field) => {
              this.row(field.label, field.description, this.fieldValue(field), (): void => { this.edit(field); })
            }, (field: Field) => field.namespace + ':' + field.key)
          }
          if (this.busy) LoadingProgress().width(28).height(28).margin(12)
          if (this.status.length > 0) {
            Text(this.status).fontSize(14).padding(12)
            if (!this.busy && this.status.includes('读取')) {
              Button('重新读取').onClick((): void => { this.load(); })
            }
          }
        }
        .width('100%')
        .constraintSize({ maxWidth: 680 })
        .padding({ left: 16, right: 16, top: 68 + this.getUIContext().px2vp(this.statusPixels), bottom: 20 })
      }
      .width('100%')
      .height('100%')
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .hitTestBehavior(this.dialogOpen ? HitTestMode.None : HitTestMode.Default)
      }
      if (this.pluginOpen) this.pluginDialog()
      }
      .width('100%')
      .height('100%')
      .bindContentCover($$this.dialogOpen, this.dialogCardCover, {
        modalTransition: ModalTransition.DEFAULT,
        backgroundColor: Color.Transparent
      })
    }
    .titleBar({
      avoidLayoutSafeArea: true,
      enableComponentSafeArea: false,
      style: {
        blurStrategy: BlurStrategy.ENABLE,
        scrollEffectOpts: {
          enableScrollEffect: true,
          scrollEffectType: ScrollEffectType.GRADIENT_BLUR
        },
        originalStyle: {
          backgroundStyle: {
            backgroundColor: $r('app.color.puretalk_bar_glass'),
            maskExtraHeight: 0,
            blurRadius: 36
          }
        },
        scrollEffectStyle: {
          backgroundStyle: {
            backgroundColor: $r('app.color.puretalk_bar_glass'),
            maskExtraHeight: 0,
            blurRadius: 36
          }
        },
        systemMaterialEffect: {
          materialType: hdsMaterial.MaterialType.IMMERSIVE,
          materialLevel: hdsMaterial.MaterialLevel.EXQUISITE
        }
      },
      content: {
        title: { mainTitle: this.title() },
        backIcon: { icon: $r('sys.symbol.chevron_left'), label: '返回', action: this.onBack },
        menu: { value: [{ content: { icon: $r('sys.symbol.xmark'), label: '关闭设置', action: this.onClose } }] }
      }
    })
    .bindToScrollable([this.scroller])
    .bindContentCover($$this.legalOpen, this.legalCover, {
      modalTransition: ModalTransition.DEFAULT,
      backgroundColor: Color.Transparent
    })
    .onBackPressed((): boolean => {
      if (this.legalOpen) { this.legalOpen = false; return true; }
      if (this.dialogOpen) { if (!this.busy) this.closeEditor(); return true; }
      this.onBack();
      return true;
    })
    .backgroundColor($r('app.color.puretalk_page_bg'))
  }
}
