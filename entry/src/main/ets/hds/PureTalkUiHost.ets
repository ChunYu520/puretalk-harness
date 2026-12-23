import { ChatPreferences } from './PureTalkPreferences';

export type ModelPickerOpen = (sessionId: string, label: string) => void;

export interface ComposerSkill {
  name: string;
  description: string;
}

export interface ConversationChrome {
  sessionId: string;
  model: string;
  ready: boolean;
  stopping: boolean;
  generating: boolean;
  welcome: boolean;
  demo: boolean;
  skills: ComposerSkill[];
}

/** Native HDS surfaces that the Kuikly layer can ask the shell to present. */
export class PureTalkUiHost {
  static openModelPicker?: ModelPickerOpen;
  static updateSession?: (sessionId: string) => void;
  static updateChrome?: (state: ConversationChrome) => void;
  static composerSent?: (sessionId: string, text: string) => void;
  static preferencesChanged?: (value: ChatPreferences) => void;
  static dismissSettingsEditor?: () => boolean;
  static openConversationLink?: (link: string) => void;
  static exportReply?: (content: string) => void;
  static replyMenu?: (canRemember: boolean, select: (action: string) => void) => void;
  static prefillStudyPrompt?: (content: string) => void;
  static openStudyPhoto?: (id: string) => void;
  static prefillStudyPhoto?: (sessionId: string, prompt: string, id: string) => void;
  static saveReplyNote?: (sessionId: string, body: string) => void;
  static rememberReply?: (sessionId: string, messageId: string, body: string) => void;
}

