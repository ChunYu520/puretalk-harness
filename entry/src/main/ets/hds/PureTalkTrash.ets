import { preferences } from '@kit.ArkData';
import { DshOhosContext } from '../kuikly/native/DshOhosContext';

export interface TrashedConversation {
  id: string;
  title: string;
  wasArchived: boolean;
}

export class PureTalkTrash {
  private static async prefs(): Promise<preferences.Preferences> {
    return preferences.getPreferences(DshOhosContext.require(), 'puretalk_conversation_trash');
  }

  static async read(): Promise<TrashedConversation[]> {
    const prefs = await PureTalkTrash.prefs();
    const raw = await prefs.get('entries', '[]');
    try {
      return JSON.parse(String(raw)) as TrashedConversation[];
    } catch (_) {
      return [];
    }
  }

  static async write(rows: TrashedConversation[]): Promise<void> {
    const prefs = await PureTalkTrash.prefs();
    await prefs.put('entries', JSON.stringify(rows));
    await prefs.flush();
  }
}
