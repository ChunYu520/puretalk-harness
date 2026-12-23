import AbilityConstant from '@ohos.app.ability.AbilityConstant';
import hilog from '@ohos.hilog';
import UIAbility from '@ohos.app.ability.UIAbility';
import Want from '@ohos.app.ability.Want';
import window from '@ohos.window';
import { Configuration, ConfigurationConstant } from '@kit.AbilityKit';
import { KuiklyRenderAdapterManager } from '@kuikly-open/render';
import { LogAdapter } from '../kuikly/adapter/LogAdapter';
import { RouterAdapter } from '../kuikly/adapter/RouterAdapter';
import { DshOhosContext } from '../kuikly/native/DshOhosContext';
import { DshRelayRuntime } from '../kuikly/native/DshRelayRuntime';
import { PureTalkShellBridge } from '../kuikly/native/PureTalkShellBridge';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(0x0000, 'testTag', '%{public}s', 'Ability onCreate');
    DshOhosContext.attach(this.context);
    DshRelayRuntime.shared.attach();
  }

  onDestroy(): void {
    hilog.info(0x0000, 'testTag', '%{public}s', 'Ability onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    // Main window is created, set main page for this ability
    hilog.info(0x0000, 'testTag', '%{public}s', 'Ability onWindowStageCreate');
    const mainWindow = windowStage.getMainWindowSync();
    mainWindow.setWindowLayoutFullScreen(true);
    AppStorage.setOrCreate<number>('puretalk_status_px',
      mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM).topRect.height);
    AppStorage.setOrCreate<number>('puretalk_navigation_px',
      mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR).bottomRect.height);
    AppStorage.setOrCreate<number>('puretalk_keyboard_top_px', 0);
    mainWindow.on('avoidAreaChange', (event: window.AvoidAreaOptions): void => {
      if (event.type === window.AvoidAreaType.TYPE_SYSTEM) {
        AppStorage.setOrCreate<number>('puretalk_status_px', event.area.topRect.height);
      } else if (event.type === window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR) {
        AppStorage.setOrCreate<number>('puretalk_navigation_px', event.area.bottomRect.height);
      } else if (event.type === window.AvoidAreaType.TYPE_KEYBOARD) {
        const rect = event.area.bottomRect;
        AppStorage.setOrCreate<number>('puretalk_keyboard_top_px', rect.height > 0 ? rect.top : 0);
      }
    });

    KuiklyRenderAdapterManager.krLogAdapter = new LogAdapter();
    KuiklyRenderAdapterManager.krRouterAdapter = new RouterAdapter();

    windowStage.loadContent('pages/Index', (err, data) => {
      if (err.code) {
        hilog.error(0x0000, 'testTag', 'Failed to load the content. Cause: %{public}s', JSON.stringify(err) ?? '');
        return;
      }
      hilog.info(0x0000, 'testTag', 'Succeeded in loading the content. Data: %{public}s', JSON.stringify(data) ?? '');
    });
  }

  onWindowStageDestroy(): void {
    // Main window is destroyed, release UI related resources
    hilog.info(0x0000, 'testTag', '%{public}s', 'Ability onWindowStageDestroy');
  }

  onForeground(): void {
    // Ability has brought to foreground
    hilog.info(0x0000, 'testTag', '%{public}s', 'Ability onForeground');
  }

  onBackground(): void {
    // Ability has back to background
    hilog.info(0x0000, 'testTag', '%{public}s', 'Ability onBackground');
  }

  onConfigurationUpdate(configuration: Configuration): void {
    if (configuration.colorMode !== undefined) {
      PureTalkShellBridge.send('colorMode',
        configuration.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK ? 'dark' : 'light');
    }
  }
}
