import { BlurStrategy, HdsNavigation, HdsNavigationMenuItemOptions, HdsNavigationTitleMode,
  hdsMaterial } from '@kit.UIDesignKit';

/**
 * HDS title-bar header for secondary surfaces.
 *
 * HDS only exposes the immersive light-sense icon treatment through its
 * navigation title bar, so sheets and drawers that are not NavDestinations use
 * this compact HdsNavigation header: the title, the optional extra action and
 * the close menu item are rendered by HDS itself and inherit the same glass
 * material as the home bar.
 */
@Component
export struct PureTalkHdsHeader {
  title: string = '';
  actionIcon?: Resource;
  actionLabel: string = '操作';
  onAction: () => void = (): void => {};
  secondaryIcon?: Resource;
  secondaryLabel: string = '操作';
  onSecondary: () => void = (): void => {};
  onClose: () => void = (): void => {};
  private stack: NavPathStack = new NavPathStack();

  private menuItems(): HdsNavigationMenuItemOptions[] {
    const items: HdsNavigationMenuItemOptions[] = [];
    if (this.actionIcon !== undefined) {
      items.push({
        content: {
          icon: this.actionIcon,
          label: this.actionLabel,
          action: (): void => { this.onAction(); }
        }
      });
    }
    if (this.secondaryIcon !== undefined) {
      items.push({
        content: {
          icon: this.secondaryIcon,
          label: this.secondaryLabel,
          action: (): void => { this.onSecondary(); }
        }
      });
    }
    items.push({
      content: {
        icon: $r('sys.symbol.xmark'),
        label: '关闭',
        action: (): void => { this.onClose(); }
      }
    });
    return items;
  }

  build() {
    HdsNavigation(this.stack) {
      Column()
    }
    .mode(NavigationMode.Stack)
    .titleMode(HdsNavigationTitleMode.MINI)
    .hideBackButton(true)
    .titleBar({
      avoidLayoutSafeArea: false,
      enableComponentSafeArea: true,
      style: {
        blurStrategy: BlurStrategy.ENABLE,
        systemMaterialEffect: {
          materialType: hdsMaterial.MaterialType.IMMERSIVE,
          materialLevel: hdsMaterial.MaterialLevel.EXQUISITE
        },
        originalStyle: {
          backgroundStyle: { backgroundColor: Color.Transparent, maskExtraHeight: 0 },
          contentStyle: {
            titleStyle: { mainTitleColor: $r('app.color.puretalk_text') },
            menuStyle: { iconColor: $r('app.color.puretalk_text') }
          }
        }
      },
      content: {
        title: { mainTitle: this.title },
        menu: { maxCount: 3, value: this.menuItems() }
      }
    })
    .width('100%')
    .height(56)
  }
}
