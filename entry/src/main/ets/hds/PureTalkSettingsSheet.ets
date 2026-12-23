import { HdsNavigation, HdsNavigationTitleMode } from '@kit.UIDesignKit';
import { curves } from '@kit.ArkUI';
import { LocalDshEndpoint } from '../kuikly/native/DshLocalHost';
import { PureTalkHdsSettings } from './PureTalkHdsSettings';
import { PureTalkHdsHeader } from './PureTalkHdsHeader';

interface SettingsLink {
  route: string;
  title: string;
  subtitle: string;
  icon: Resource;
}

const LINKS: SettingsLink[] = [
  { route: 'models', title: '模型服务商', subtitle: '自定义 API、凭据和默认模型', icon: $r('sys.symbol.person_2') },
  { route: 'agents', title: '智能体与工具', subtitle: '默认预设、工具并发和子智能体', icon: $r('sys.symbol.gearshape') },
  { route: 'web', title: '联网搜索', subtitle: '搜索来源、频率和计费方式', icon: $r('sys.symbol.magnifyingglass') },
  { route: 'appearance', title: '通用与外观', subtitle: '主题、字号、工作步骤和发送', icon: $r('sys.symbol.circle_lefthalf_inset_filled') },
  { route: 'plugins', title: '内核插件', subtitle: '随应用安装的插件和运行状态', icon: $r('sys.symbol.doc_plaintext_and_pencil') },
  { route: 'kernel', title: '内核管理', subtitle: '检查更新、导入和恢复内置内核', icon: $r('sys.symbol.arrow_clockwise') },
  { route: 'about', title: '关于 PureTalk Harness', subtitle: '', icon: $r('sys.symbol.info_circle') }
];

@Component
export struct PureTalkSettingsSheet {
  endpoint: LocalDshEndpoint = { port: 0, token: '' };
  @Link detailOpen: boolean;
  @Watch('handleBackTick') @Prop dismissDetailTick: number = 0;
  onClose: () => void = (): void => {};
  @State private detailRoute: string = '';
  @State private detailMounted: boolean = false;
  @State private detailExpanded: boolean = false;
  @State private panelWidth: number = 0;
  @State private panelHeight: number = 0;
  private sourceX: number = 0;
  private sourceY: number = 0;
  private sourceWidth: number = 0;
  private sourceHeight: number = 0;
  private expandFrame: number = -1;

  private handleBackTick(): void {
    this.closeDetail();
  }

  private closeDetail(): void {
    if (!this.detailMounted || !this.detailOpen) return;
    this.detailOpen = false;
    if (this.expandFrame >= 0) {
      clearTimeout(this.expandFrame);
      this.expandFrame = -1;
    }
    if (!this.detailExpanded) {
      this.detailMounted = false;
      return;
    }
    this.getUIContext().animateTo({
      curve: curves.springMotion(0.52, 0.88, 0.10),
      onFinish: (): void => { this.detailMounted = false; }
    }, (): void => { this.detailExpanded = false; });
  }

  private showDetail(route: string): void {
    if (this.detailMounted) return;
    const context = this.getUIContext();
    const components = context.getComponentUtils();
    const panel = components.getRectangleById('puretalk-settings-surface');
    const source = components.getRectangleById('puretalk-setting-' + route);
    this.panelWidth = context.px2vp(panel.size.width);
    this.panelHeight = context.px2vp(panel.size.height);
    this.sourceX = context.px2vp(source.windowOffset.x - panel.windowOffset.x);
    this.sourceY = context.px2vp(source.windowOffset.y - panel.windowOffset.y);
    this.sourceWidth = context.px2vp(source.size.width);
    this.sourceHeight = context.px2vp(source.size.height);
    this.detailRoute = route;
    this.detailOpen = true;
    this.detailMounted = true;
  }

  private expandDetail(): void {
    this.expandFrame = setTimeout((): void => {
      this.expandFrame = -1;
      if (!this.detailOpen) return;
      this.getUIContext().animateTo({ curve: curves.springMotion(0.49, 0.78, 0.08) },
        (): void => { this.detailExpanded = true; });
    }, 16);
  }

  aboutToDisappear(): void {
    if (this.expandFrame >= 0) clearTimeout(this.expandFrame);
  }

  @Builder private settingRow(item: SettingsLink) {
    Row() {
      SymbolGlyph(item.icon)
        .fontSize(23)
        .renderingStrategy(SymbolRenderingStrategy.SINGLE)
        .fontColor([$r('app.color.puretalk_text')])
        .width(28)
        .accessibilityLevel('no')
      Column({ space: 4 }) {
        Text(item.title).fontSize(16).fontWeight(FontWeight.Medium).fontColor($r('app.color.puretalk_text'))
        if (item.subtitle.length > 0) {
          Text(item.subtitle).fontSize(12).fontColor($r('app.color.puretalk_secondary'))
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .margin({ left: 12 })
      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(16)
        .fontColor([$r('app.color.puretalk_secondary')])
        .accessibilityLevel('no')
    }
    .width('100%')
    .constraintSize({ minHeight: 56 })
    .padding({ left: 16, right: 16, top: 14, bottom: 14 })
    .backgroundColor($r('app.color.puretalk_card'))
    .borderRadius(18)
    .id('puretalk-setting-' + item.route)
    .stateStyles({ pressed: { .scale({ x: 0.97, y: 0.95 }) }, normal: { .scale({ x: 1, y: 1 }) } })
    .onClick((): void => { this.showDetail(item.route); })
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        PureTalkHdsHeader({ title: '设置', onClose: (): void => { this.onClose(); } })
        List({ space: 10 }) {
          ListItem() {
            Column({ space: 8 }) {
              Image($r('app.media.logo_brand')).width(76).height(56).objectFit(ImageFit.Contain)
              Text('PureTalk Harness').fontSize(20).fontWeight(FontWeight.Bold).fontColor($r('app.color.puretalk_text'))
            }
            .width('100%')
            .padding({ top: 12, bottom: 10 })
          }
          ForEach(LINKS, (item: SettingsLink) => {
            if (item.route === 'models' || item.route === 'appearance' || item.route === 'about') {
              ListItem() {
                Text(item.route === 'models' ? '会话服务' : item.route === 'appearance' ? '应用' : '关于')
                  .fontSize(14).fontWeight(FontWeight.Medium).fontColor($r('app.color.puretalk_secondary'))
                  .width('100%').padding({ top: 8, left: 6 })
              }
            }
            ListItem() {
              this.settingRow(item)
            }
          }, (item: SettingsLink) => item.route)
        }
        .width('100%')
        .constraintSize({ maxWidth: 600 })
        .layoutWeight(1)
        .padding({ left: 20, right: 20, bottom: 20 })
        .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
        .chainAnimation(true)
        .scrollBar(BarState.Off)
      }
      .width('100%')
      .height('100%')
      .opacity(this.detailExpanded ? 0.16 : 1)
      .hitTestBehavior(this.detailMounted ? HitTestMode.None : HitTestMode.Default)
      if (this.detailMounted) {
        Stack({ alignContent: Alignment.TopStart }) {
          PureTalkSettingsDetail({
            endpoint: this.endpoint,
            section: this.detailRoute,
            onBack: (): void => { this.closeDetail(); },
            onClose: this.onClose
          })
          .width(this.panelWidth > 0 ? this.panelWidth : '100%')
          .height(this.panelHeight > 0 ? this.panelHeight : '100%')
          .position({ x: 0, y: 0 })
        }
        .width(this.panelWidth <= 0 ? '100%' : (this.detailExpanded || this.sourceWidth <= 0 ? this.panelWidth : this.sourceWidth))
        .height(this.panelHeight <= 0 ? '100%' : (this.detailExpanded || this.sourceHeight <= 0 ? this.panelHeight : this.sourceHeight))
        .translate({ x: this.detailExpanded ? 0 : this.sourceX, y: this.detailExpanded ? 0 : this.sourceY })
        .opacity(this.detailExpanded ? 1 : 0)
        .borderRadius(this.detailExpanded ? 0 : 18)
        .clip(true)
        .onAppear((): void => { this.expandDetail(); })
      }
    }
    .width('100%')
    .height('100%')
    .clip(true)
    .id('puretalk-settings-surface')
    .backgroundColor($r('app.color.puretalk_page_bg'))
  }
}

@Component
export struct PureTalkSettingsDetail {
  endpoint: LocalDshEndpoint = { port: 0, token: '' };
  section: string = '';
  onBack: () => void = (): void => {};
  onClose: () => void = (): void => {};
  private stack: NavPathStack = new NavPathStack();

  aboutToAppear(): void {
    this.stack.setInterception({
      willShow: (_from: NavDestinationContext | NavBar, to: NavDestinationContext | NavBar,
        operation: NavigationOperation): void => {
        if (operation === NavigationOperation.POP && to === 'navBar') this.onBack();
      }
    });
    this.stack.pushPathByName(this.section, '', false);
  }

  @Builder private detail(name: string, _param: Object) {
    PureTalkHdsSettings({
      endpoint: this.endpoint,
      section: name,
      onBack: this.onBack,
      onClose: this.onClose
    })
  }

  build() {
    HdsNavigation(this.stack) {
      Column()
    }
    .navDestination(this.detail)
    .hideNavBar(true)
    .titleMode(HdsNavigationTitleMode.MINI)
    .mode(NavigationMode.Stack)
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.puretalk_page_bg'))
  }
}
