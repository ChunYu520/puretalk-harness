import { KuiklyRenderCallback } from '@kuikly-open/render';
import { mapOf } from './DshJson';

export class PureTalkShellBridge {
  private static actions?: KuiklyRenderCallback;

  static subscribe(callback: KuiklyRenderCallback): void {
    PureTalkShellBridge.actions = callback;
  }

  static unsubscribe(callback: KuiklyRenderCallback): void {
    if (PureTalkShellBridge.actions === callback) PureTalkShellBridge.actions = undefined;
  }

  static send(action: string, id: string = ''): void {
    PureTalkShellBridge.actions?.(mapOf(['action', 'id'], [action, id]));
  }
}
