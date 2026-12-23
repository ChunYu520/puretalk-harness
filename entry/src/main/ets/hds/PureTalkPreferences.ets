import { preferences } from '@kit.ArkData';
import { ConfigurationConstant } from '@kit.AbilityKit';
import { DshOhosContext } from '../kuikly/native/DshOhosContext';

export interface ChatPreferences {
  theme: string;
  workSteps: string;
  busySend: string;
  usage: string;
}

export function defaultChatPreferences(): ChatPreferences {
  return { theme: 'system', workSteps: 'compact', busySend: 'queue', usage: 'detailed' };
}

export class PureTalkPreferences {
  private static store(): Promise<preferences.Preferences> {
    return preferences.getPreferences(DshOhosContext.require(), 'puretalk_chat_ui');
  }

  static async read(): Promise<ChatPreferences> {
    const store = await PureTalkPreferences.store();
    const defaults = defaultChatPreferences();
    return {
      theme: String(await store.get('theme', defaults.theme)),
      workSteps: String(await store.get('workSteps', defaults.workSteps)),
      busySend: String(await store.get('busySend', defaults.busySend)),
      usage: String(await store.get('usage', defaults.usage))
    };
  }

  static async save(key: string, value: string): Promise<ChatPreferences> {
    const store = await PureTalkPreferences.store();
    await store.put(key, value);
    await store.flush();
    const settings = await PureTalkPreferences.read();
    if (key === 'theme') PureTalkPreferences.applyTheme(settings.theme);
    return settings;
  }

  static applyTheme(theme: string): void {
    const value = theme === 'dark' ? ConfigurationConstant.ColorMode.COLOR_MODE_DARK :
      theme === 'light' ? ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT :
      ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
    DshOhosContext.require().getApplicationContext().setColorMode(value);
  }
}
