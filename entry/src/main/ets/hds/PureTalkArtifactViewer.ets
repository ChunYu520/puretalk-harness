import { fileIo, fileUri, picker } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { filePreview } from '@kit.PreviewKit';
import { LocalDshEndpoint } from '../kuikly/native/DshLocalHost';
import { DshOhosContext } from '../kuikly/native/DshOhosContext';
import { PureTalkLocalApi } from '../kuikly/native/PureTalkLocalApi';
import { jsonNumber, jsonString, mapOf } from '../kuikly/native/DshJson';
import { DraftAttachment } from './PureTalkDraftAttachment';
import { PureTalkHdsHeader } from './PureTalkHdsHeader';
import { StaticPage } from './StaticPage';

export async function saveConversationFile(name: string, bytes: Uint8Array): Promise<boolean> {
  const paths = await new picker.DocumentViewPicker(DshOhosContext.require()).save({ newFileNames: [safeName(name)] });
  if (paths.length === 0) return false;
  await writeFile(paths[0], bytes);
  return true;
}

function safeName(name: string): string {
  const clean = name.replace(/[\\/:*?"<>|\x00-\x1f]/g, '_').replace(/^\.+/, '').slice(0, 180);
  return clean || '文件';
}

function mimeOf(name: string): string {
  const ext = name.split('.').pop()?.toLowerCase() ?? '';
  switch (ext) {
    case 'pdf': return 'application/pdf';
    case 'html':
    case 'htm': return 'text/html';
    case 'txt': return 'text/plain';
    case 'md': return 'text/markdown';
    case 'csv': return 'text/csv';
    case 'json': return 'application/json';
    case 'png': return 'image/png';
    case 'jpg':
    case 'jpeg': return 'image/jpeg';
    case 'gif': return 'image/gif';
    case 'webp': return 'image/webp';
    case 'svg': return 'image/svg+xml';
    case 'doc': return 'application/msword';
    case 'docx': return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
    case 'xls': return 'application/vnd.ms-excel';
    case 'xlsx': return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
    case 'ppt': return 'application/vnd.ms-powerpoint';
    case 'pptx': return 'application/vnd.openxmlformats-officedocument.presentationml.presentation';
    case 'zip': return 'application/zip';
    default: return 'application/octet-stream';
  }
}

async function writeFile(path: string, bytes: Uint8Array, create: boolean = false): Promise<void> {
  const flags = fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC |
    (create ? fileIo.OpenMode.CREATE : 0);
  const file = await fileIo.open(path, flags);
  try {
    if (bytes.length > 0) {
      const data = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer;
      if (await fileIo.write(file.fd, data) !== bytes.byteLength) throw new Error('文件未完整写入');
    }
  } finally {
    await fileIo.close(file);
  }
}

@Component
export struct PureTalkArtifactViewer {
  endpoint: LocalDshEndpoint = { port: 0, token: '' };
  link: string = '';
  sessionId: string = '';
  draft?: DraftAttachment = undefined;
  onClose: () => void = (): void => {};
  onBrowse: () => void = (): void => {};
  @State private name: string = '';
  @State private byteCount: number = 0;
  @State private text: string = '';
  @State private htmlPreview: boolean = false;
  @State private image: string = '';
  @State private available: boolean = false;
  @State private busy: boolean = false;
  @State private status: string = '';
  private bytes: Uint8Array = new Uint8Array(0);

  aboutToAppear(): void { this.load(); }

  private async load(): Promise<void> {
    this.busy = true;
    this.status = '';
    try {
      let data = '';
      if (this.draft) {
        this.name = this.draft.name;
        this.byteCount = this.draft.bytes;
        data = this.draft.data;
      } else {
        const result = await PureTalkLocalApi.call(this.endpoint, 'artifact.read',
          mapOf(['link', 'sessionId'], [this.link, this.sessionId]));
        this.name = jsonString(result, 'name', '工作区文件');
        this.byteCount = jsonNumber(result, 'size');
        data = jsonString(result, 'data');
      }
      this.bytes = data ? await new util.Base64Helper().decode(data) : new Uint8Array(0);
      if (this.bytes.byteLength !== this.byteCount) throw new Error('文件未完整读取');
      this.available = true;
      const ext = this.name.split('.').pop()?.toLowerCase() ?? '';
      if (this.draft?.mediaType?.startsWith('image/') && data && !['html', 'htm'].includes(ext)) {
        this.image = 'data:' + this.draft.mediaType + ';base64,' + data;
      } else if (!this.draft && ['png', 'jpg', 'jpeg', 'gif', 'webp'].includes(ext) && data) {
        const mime = ext === 'jpg' ? 'jpeg' : ext;
        this.image = `data:image/${mime};base64,${data}`;
      } else if (['txt', 'md', 'csv', 'json', 'log', 'ts', 'js', 'kt', 'py', 'html', 'htm', 'yaml', 'yml', 'xml', 'svg'].includes(ext)) {
        this.htmlPreview = ext === 'html' || ext === 'htm';
        const preview = new util.TextDecoder('utf-8').decodeToString(this.bytes.subarray(0, 64 * 1024));
        this.text = preview + (this.byteCount > 64 * 1024 ? '\n\n… 另存可获得完整文件' : '');
        if (!this.byteCount) this.status = '这是一个空文件';
      }
    } catch (error) {
      this.available = false;
      this.status = (error as Error).message || '无法读取文件';
    } finally {
      this.busy = false;
    }
  }

  private async save(): Promise<void> {
    if (!this.available || this.busy) return;
    this.busy = true;
    try {
      if (await saveConversationFile(this.name, this.bytes)) this.status = '已保存到文件';
    } catch (_) {
      this.status = '无法保存到选择的位置，请重试';
    } finally {
      this.busy = false;
    }
  }

  private async preview(): Promise<void> {
    if (!this.available || this.busy) return;
    const context = DshOhosContext.require();
    this.busy = true;
    this.status = '';
    try {
      const path = `${context.cacheDir}/puretalk-${Date.now()}-${safeName(this.name)}`;
      await writeFile(path, this.bytes, true);
      const uri = fileUri.getUriFromPath(path);
      const mime = mimeOf(this.name);
      if (await filePreview.canPreview(context, uri)) {
        await filePreview.openPreview(context, { title: this.name, uri: uri, mimeType: mime });
      } else {
        this.status = '系统预览暂不支持此格式，可以另存后用对应应用打开';
      }
    } catch (_) {
      this.status = '无法交给系统应用打开，可以另存后用对应应用打开';
    } finally {
      this.busy = false;
    }
  }

  build() {
    Column({ space: 12 }) {
      PureTalkHdsHeader({
        title: this.name || '工作区文件',
        actionIcon: this.htmlPreview ? undefined : $r('sys.symbol.share'),
        actionLabel: '用系统应用打开',
        onAction: (): void => {
          if (!/\.html?$/i.test(this.name)) this.preview();
        },
        secondaryIcon: $r('sys.symbol.save'),
        secondaryLabel: '另存到文件',
        onSecondary: (): void => { this.save(); },
        onClose: this.onClose
      })
      if (this.available) {
        Row({ space: 8 }) {
          Text(this.byteCount < 1024 ? `${this.byteCount} B` : `${(this.byteCount / 1024).toFixed(1)} KB`)
            .fontSize(13).fontColor($r('app.color.puretalk_secondary')).layoutWeight(1)
        }.width('100%')
      }
      if (this.busy) LoadingProgress().width(26).height(26)
      if (this.status) Text(this.status).fontSize(14).fontColor($r('app.color.puretalk_secondary')).width('100%')
      if (!this.draft && !this.available && !this.busy && this.status) {
        Button('查看工作区文件', { buttonStyle: ButtonStyleMode.TEXTUAL }).onClick(this.onBrowse)
      }
      if (this.image || this.text) {
        Scroll() {
          Column() {
            if (this.image) Image(this.image).objectFit(ImageFit.Contain).width('100%')
            else if (this.htmlPreview) StaticPage({ source: this.text })
            else Text(this.text).fontSize(14).padding(12).width('100%').textSelectable(TextSelectableMode.SELECTABLE_UNFOCUSABLE)
              .fontColor($r('app.color.puretalk_text'))
          }.width('100%')
        }.width('100%').layoutWeight(1).align(Alignment.TopStart)
          .backgroundColor($r('app.color.puretalk_card')).borderRadius(16)
      }
    }.padding(16).width('100%').height('100%')
  }
}
