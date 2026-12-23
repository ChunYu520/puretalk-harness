import { pasteboard } from '@kit.BasicServicesKit';
import { promptAction } from '@kit.ArkUI';
import { KRAny } from '@kuikly-open/render';
import { KuiklyRenderBaseModule } from '@kuikly-open/render';
import { KuiklyRenderCallback } from '@kuikly-open/render';
import router from '@ohos.router';
import { jsonBool, jsonString, mapOf, moduleParams } from '../native/DshJson';
import { DshSshKeyStore } from '../native/DshSshKeyStore';
import { DshOhosContext, dshError } from '../native/DshOhosContext';
import { PureTalkShellBridge } from '../native/PureTalkShellBridge';
import { ComposerSkill, PureTalkUiHost } from '../../hds/PureTalkUiHost';
import { PureTalkStudyPhotos } from '../../hds/PureTalkStudyPhotos';
import { PureTalkCode } from '../../hds/PureTalkCode';

const UNSUPPORTED = 'unsupported bridge method';

export class KRBridgeModule extends KuiklyRenderBaseModule {
  static readonly MODULE_NAME = 'HRBridgeModule';
  private shellCallback?: KuiklyRenderCallback;

  onDestroy(): void {
    if (this.shellCallback) PureTalkShellBridge.unsubscribe(this.shellCallback);
  }

  syncMode(): boolean {
    return false;
  }

  call(method: string, params: KRAny, callback: KuiklyRenderCallback): KRAny {
    switch (method) {
      case 'localCode': {
        const data = moduleParams(params as Object);
        const ticket = jsonString(data, 'ticket');
        PureTalkCode.handle(data, (log: string) => {
          PureTalkShellBridge.send('pythonLog', JSON.stringify(mapOf(['ticket','log'], [ticket,log])));
        }).then((reply: Record<string, Object>) => {
          callback(reply);
        }).catch(() => { callback(mapOf(['status'], ['无法读取本机记录'])); });
        break;
      }
      case 'watchPureTalkShell':
        if (this.shellCallback) PureTalkShellBridge.unsubscribe(this.shellCallback);
        this.shellCallback = callback;
        PureTalkShellBridge.subscribe(callback);
        break;
      case 'unwatchPureTalkShell':
        if (this.shellCallback) PureTalkShellBridge.unsubscribe(this.shellCallback);
        this.shellCallback = undefined;
        break;
      case 'copyToPasteboard':
        this.copyToPasteboard(params);
        break;
      case 'toast':
        this.toast(params);
        break;
      case 'currentTimestamp':
        return Date.now().toString();
      case 'closePage':
        router.back();
        break;
      case 'closeKeyboard':
        AppStorage.get<UIContext>('context')?.getFocusController().clearFocus();
        break;
      case 'setSystemBarsDimmed':
        break;
      case 'pickSshKey':
        this.pickSshKey(callback);
        break;
      case 'importSshKey':
        this.importSshKey(params, callback);
        break;
      case 'validateSshKey':
        this.validateSshKey(params, callback);
        break;
      case 'deleteSshKey':
        this.deleteSshKey(params);
        break;
      case 'openModelPicker':
        this.openModelPicker(params);
        break;
      case 'updatePureTalkSession':
        PureTalkUiHost.updateSession?.(jsonString(moduleParams(params as Object), 'sessionId'));
        break;
      case 'updateConversationChrome':
        this.updateConversationChrome(params);
        break;
      case 'composerSent': {
        const data = moduleParams(params as Object);
        PureTalkUiHost.composerSent?.(jsonString(data, 'sessionId'), jsonString(data, 'text'));
        break;
      }
      case 'openConversationLink':
        PureTalkUiHost.openConversationLink?.(jsonString(moduleParams(params as Object), 'link'));
        break;
      case 'replyMenu': {
        const show = PureTalkUiHost.replyMenu;
        if (!show) callback({});
        else show(jsonBool(moduleParams(params as Object), 'remember'), (action: string): void => {
          callback(mapOf(['action'], [action]));
        });
        break;
      }
      case 'exportReply':
        PureTalkUiHost.exportReply?.(jsonString(moduleParams(params as Object), 'content'));
        break;
      case 'prefillStudyPrompt':
        PureTalkUiHost.prefillStudyPrompt?.(jsonString(moduleParams(params as Object), 'prompt'));
        break;
      case 'pickStudyPhoto':
        PureTalkStudyPhotos.pick().then((id: string): void => { callback(mapOf(['id'], [id])); })
          .catch((): void => { this.toast(JSON.stringify(mapOf(['content'], ['无法保存手写图，请检查图片大小']))); callback({}); });
        break;
      case 'removeStudyPhoto':
        PureTalkStudyPhotos.remove(jsonString(moduleParams(params as Object), 'id'));
        break;
      case 'openStudyPhoto':
        PureTalkUiHost.openStudyPhoto?.(jsonString(moduleParams(params as Object), 'id'));
        break;
      case 'prefillStudyPhoto': {
        const data = moduleParams(params as Object);
        PureTalkUiHost.prefillStudyPhoto?.(jsonString(data, 'sessionId'), jsonString(data, 'prompt'), jsonString(data, 'id'));
        break;
      }
      case 'saveReplyNote': {
        const data = moduleParams(params as Object);
        PureTalkUiHost.saveReplyNote?.(jsonString(data, 'sessionId'), jsonString(data, 'body'));
        break;
      }
      case 'rememberReply': {
        const data = moduleParams(params as Object);
        PureTalkUiHost.rememberReply?.(jsonString(data, 'sessionId'), jsonString(data, 'messageId'), jsonString(data, 'body'));
        break;
      }
      default:
        callback(mapOf(['code', 'message'], [-1, UNSUPPORTED]));
        break;
    }
    return null;
  }

  private copyToPasteboard(params: KRAny): void {
    const content = jsonString(moduleParams(params as Object), 'content');
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, content);
    pasteboard.getSystemPasteboard().setData(data);
  }

  private toast(params: KRAny): void {
    const content = jsonString(moduleParams(params as Object), 'content');
    try {
      promptAction.showToast({ message: content, duration: 2000 });
    } catch (error) {
      dshError('toast failed', error as Object);
    }
  }

  private pickSshKey(callback: KuiklyRenderCallback): void {
    const slot = DshOhosContext.bindOnce((value: Record<string, Object>) => callback(value));
    new DshSshKeyStore().pickKey().then((uri: string) => {
      DshOhosContext.postToMain(slot, mapOf(['uri'], [uri]));
    }).catch((error: Object) => {
      dshError('pickSshKey failed', error);
      DshOhosContext.postToMain(slot, mapOf(['uri'], ['']));
    });
  }

  private importSshKey(params: KRAny, callback: KuiklyRenderCallback): void {
    const uri = jsonString(moduleParams(params as Object), 'uri');
    const keyId = new DshSshKeyStore().importUri(uri);
    if (keyId.length === 0) {
      callback(mapOf(['ok', 'message'], [false, '无法导入 SSH 私钥']));
      return;
    }
    callback(mapOf(['ok', 'keyId'], [true, keyId]));
  }

  private validateSshKey(params: KRAny, callback: KuiklyRenderCallback): void {
    callback(mapOf(['valid'], [false]));
  }

  private deleteSshKey(params: KRAny): void {
    const keyId = jsonString(moduleParams(params as Object), 'keyId');
    new DshSshKeyStore().deleteKey(keyId);
  }

  private openModelPicker(params: KRAny): void {
    const data = moduleParams(params as Object);
    PureTalkUiHost.openModelPicker?.(jsonString(data, 'sessionId'), jsonString(data, 'label'));
  }

  private updateConversationChrome(params: KRAny): void {
    const data = moduleParams(params as Object);
    PureTalkUiHost.updateChrome?.({
      sessionId: jsonString(data, 'sessionId'),
      model: jsonString(data, 'model'),
      ready: data['ready'] === true,
      stopping: data['stopping'] === true,
      generating: data['generating'] === true,
      welcome: data['welcome'] === true,
      demo: data['demo'] === true,
      skills: (data['skills'] as ComposerSkill[]) ?? []
    });
  }
}
