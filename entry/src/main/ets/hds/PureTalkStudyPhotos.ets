import { fileIo } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { DshOhosContext } from '../kuikly/native/DshOhosContext';
import { DraftAttachment, pickConversationAttachment } from './PureTalkDraftAttachment';

export class PureTalkStudyPhotos {
  private static root(): string {
    return DshOhosContext.filesDir() + '/study-photos';
  }

  private static path(id: string): string {
    if (!/^[0-9a-f-]{36}$/.test(id)) throw new Error('找不到手写图');
    return PureTalkStudyPhotos.root() + '/' + id + '.json';
  }

  static async pick(): Promise<string> {
    const image = await pickConversationAttachment(true);
    if (!image) return '';
    if (!image.mediaType) throw new Error('请选择可预览的图片');
    const id = util.generateRandomUUID();
    try {
      await fileIo.mkdir(PureTalkStudyPhotos.root());
    } catch (_) {
      if (!await fileIo.access(PureTalkStudyPhotos.root())) throw new Error('无法保存手写图');
    }
    image.id = id;
    const path = PureTalkStudyPhotos.path(id);
    const file = await fileIo.open(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY);
    try {
      const bytes = new util.TextEncoder().encodeInto(JSON.stringify(image));
      const written = await fileIo.write(file.fd, bytes.buffer);
      if (written !== bytes.byteLength) throw new Error('手写图未完整保存');
    } finally {
      await fileIo.close(file);
    }
    return id;
  }

  static async read(id: string): Promise<DraftAttachment> {
    const raw = await fileIo.readText(PureTalkStudyPhotos.path(id));
    const image = JSON.parse(raw) as DraftAttachment;
    if (!image.data || !/^image\/(jpeg|png|gif|webp)$/.test(image.mediaType)) throw new Error('找不到手写图');
    return image;
  }

  static async remove(id: string): Promise<void> {
    try { await fileIo.unlink(PureTalkStudyPhotos.path(id)); } catch (_) {}
  }
}
