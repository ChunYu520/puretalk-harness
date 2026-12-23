import { LocalDshEndpoint } from '../kuikly/native/DshLocalHost';
import { PureTalkLocalApi } from '../kuikly/native/PureTalkLocalApi';
import { PureTalkUiHost } from './PureTalkUiHost';
import { asRecord, jsonObject, jsonString, mapOf } from '../kuikly/native/DshJson';
import { PureTalkSettingsDetail } from './PureTalkSettingsSheet';

// Inspect reference status only. No keys, prompts or provider requests.
export async function needsProvider(endpoint: LocalDshEndpoint): Promise<boolean> {
  const settings = await PureTalkLocalApi.call(endpoint, 'settings.describe');
  if (!Array.isArray(settings['namespaces'])) return false;
  const refs: string[] = ['DEEPSEEK_API_KEY'];
  for (const raw of settings['namespaces'] as Object[]) {
    const section = asRecord(raw);
    const ns = jsonString(section, 'ns');
    const value = jsonObject(section, 'value');
    if (ns === 'llm-deepseek-api-key' || ns === 'llm-deepseek') {
      const ref = jsonString(value, 'apiKeyEnv');
      if (ref && !refs.includes(ref)) refs.push(ref);
    }
    if (ns === 'llm-pi-ai') {
      const providers = jsonObject(value, 'providers');
      for (const id of Object.keys(providers)) {
        const ref = jsonString(jsonObject(providers, id), 'apiKeyEnv');
        if (ref && !refs.includes(ref)) refs.push(ref);
      }
    }
  }
  const response = await PureTalkLocalApi.call(endpoint, 'credentials.describe', mapOf(['refs'], [refs]));
  const status = jsonObject(response, 'credentials');
  return refs.every((ref: string) => jsonObject(status, ref)['configured'] === false);
}

@Component
export struct ProviderWelcome {
  endpoint: LocalDshEndpoint = { port: 0, token: '' };
  enter: () => void = () => {};
  @State private configuring: boolean = false;
  @State private checking: boolean = false;
  @State private notice: string = '';
  @State private logo: number = 0;
  @State private title: number = 0;
  @State private controls: number = 0;
  @State private fade: number = 1;
  @State private leaving: boolean = false;
  private frame: number = -1;
  private mounted: boolean = false;

  aboutToAppear(): void {
    this.mounted = true;
    this.frame = setTimeout(() => {
      if (!this.mounted || this.leaving) return;
      const context = this.getUIContext();
      context.animateTo({ duration: 280, curve: Curve.EaseOut }, () => { this.logo = 1; });
      context.animateTo({ duration: 280, delay: 60, curve: Curve.EaseOut }, () => { this.title = 1; });
      context.animateTo({ duration: 300, delay: 120, curve: Curve.EaseOut }, () => { this.controls = 1; });
    }, 32);
  }

  aboutToDisappear(): void {
    this.mounted = false;
    clearTimeout(this.frame);
  }

  private finish(): void {
    if (!this.mounted || this.leaving) return;
    this.leaving = true;
    this.getUIContext().animateTo({
      duration: 180, curve: Curve.EaseIn,
      onFinish: () => { if (this.mounted) this.enter(); }
    }, () => { this.fade = 0; });
  }

  private async closeSettings(): Promise<void> {
    if (this.checking) return;
    this.configuring = false;
    this.checking = true;
    try {
      if (!await needsProvider(this.endpoint)) this.finish();
      else this.notice = '还没有保存密钥，你也可以稍后在设置里添加。';
    } catch (_) {
      this.notice = '暂时无法读取配置，可先进入首页。';
    } finally { this.checking = false; }
  }

  @Builder private providers() {
    PureTalkSettingsDetail({
      endpoint: this.endpoint, section: 'models',
      onBack: () => { this.closeSettings(); }, onClose: () => { this.closeSettings(); }
    })
  }

  build() {
    Column() {
      Scroll() {
        Column({ space: 14 }) {
          Image($r('app.media.puretalk_logo')).width(116).height(88).objectFit(ImageFit.Contain)
            .opacity(this.logo).scale({ x: 0.94 + 0.06 * this.logo, y: 0.94 + 0.06 * this.logo })
          Text('欢迎使用 PureTalk Harness').fontSize(23).fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.puretalk_text')).textAlign(TextAlign.Center)
            .opacity(this.title).translate({ y: 8 * (1 - this.title) })
          Text('让梦想成为现实。').fontSize(16).fontColor($r('app.color.puretalk_secondary'))
            .opacity(this.title).translate({ y: 8 * (1 - this.title) })
          Column({ space: 10 }) {
            Text('先连接你的模型').fontSize(18).fontWeight(FontWeight.Medium).width('100%')
              .fontColor($r('app.color.puretalk_text'))
            Text('选择已有服务商并填写 API Key，或添加自定义 API 地址和模型 ID。保存后选择新会话默认模型，再返回这里开始对话。')
              .fontSize(15).lineHeight(24).width('100%').fontColor($r('app.color.puretalk_secondary'))
          }.padding(20).margin({ top: 14, bottom: 6 }).width('100%')
            .backgroundColor($r('app.color.puretalk_card')).borderRadius(22)
            .opacity(this.controls).translate({ y: 12 * (1 - this.controls) })
          if (this.notice) {
            Text(this.notice).fontSize(14).fontColor($r('app.color.puretalk_secondary'))
          }
          Button(this.checking ? '正在检查配置…' : '配置模型服务商').width('100%').height(48)
            .opacity(this.controls).translate({ y: 12 * (1 - this.controls) })
            .enabled(!this.checking).onClick(() => { this.configuring = true; })
          Button('稍后配置', { buttonStyle: ButtonStyleMode.TEXTUAL })
            .opacity(this.controls).translate({ y: 12 * (1 - this.controls) })
            .onClick(() => { this.finish(); })
        }.width('100%').constraintSize({ maxWidth: 480 }).padding({ left: 24, right: 24, top: 56, bottom: 40 })
      }.width('100%').height('100%').opacity(this.fade)
        .hitTestBehavior(this.leaving || this.controls === 0 ? HitTestMode.None : HitTestMode.Default)
    }.width('100%').height('100%').backgroundColor($r('app.color.puretalk_page_bg'))
      .bindSheet($$this.configuring, this.providers(), {
        height: '90%', showClose: false, dragBar: true,
        backgroundColor: $r('app.color.puretalk_page_bg'),
        onWillDismiss: (action: DismissSheetAction) => {
          if (PureTalkUiHost.dismissSettingsEditor?.()) return;
          action.dismiss();
          this.closeSettings();
        }
      })
  }
}
