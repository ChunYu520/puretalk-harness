import { fileIo, picker } from '@kit.CoreFileKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { util } from '@kit.ArkTS';
import { DshOhosContext } from '../kuikly/native/DshOhosContext';

export interface DraftAttachment {
  id: string;
  name: string;
  bytes: number;
  mediaType: string;
  data: string;
}

function imageType(bytes: Uint8Array): string {
  if (bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4E && bytes[3] === 0x47) return 'image/png';
  if (bytes[0] === 0xFF && bytes[1] === 0xD8 && bytes[2] === 0xFF) return 'image/jpeg';
  if (bytes[0] === 0x47 && bytes[1] === 0x49 && bytes[2] === 0x46 && bytes[3] === 0x38) return 'image/gif';
  if (bytes[0] === 0x52 && bytes[1] === 0x49 && bytes[2] === 0x46 && bytes[3] === 0x46 &&
      bytes[8] === 0x57 && bytes[9] === 0x45 && bytes[10] === 0x42 && bytes[11] === 0x50) return 'image/webp';
  return '';
}

export async function pickConversationAttachment(photo: boolean): Promise<DraftAttachment | undefined> {
  let uris: string[];
  if (photo) {
    const result = await new photoAccessHelper.PhotoViewPicker().select({
      MIMEType: photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE,
      maxSelectNumber: 1
    });
    uris = result.photoUris;
  } else {
    uris = await new picker.DocumentViewPicker(DshOhosContext.require()).select({ maxSelectNumber: 1 });
  }
  if (!uris.length) return undefined;
  const uri = uris[0];
  const file = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
  try {
    const size = (await fileIo.stat(file.fd)).size;
    if (size <= 0 || size > 4 * 1024 * 1024) throw new Error('请选择 4 MB 以内的非空文件');
    const data = new Uint8Array(size);
    let offset = 0;
    while (offset < size) {
      const buffer = new ArrayBuffer(Math.min(size - offset, 256 * 1024));
      const count = await fileIo.read(file.fd, buffer, { offset: offset });
      if (count <= 0) throw new Error('文件未完整读取');
      data.set(new Uint8Array(buffer, 0, count), offset);
      offset += count;
    }
    const mediaType = imageType(data);
    if (photo && !mediaType) throw new Error('请选择 JPEG、PNG、GIF 或 WebP 图片');
    let name = uri.split('/').pop() || '附件';
    try { name = decodeURIComponent(name); } catch (_) {}
    name = name.replace(/[\\/:*?"<>|\x00-\x1f]/g, '_').slice(0, 150) || '附件';
    return { id: Date.now().toString() + ':' + size, name: name, bytes: size, mediaType: mediaType,
      data: await new util.Base64Helper().encodeToString(data) };
  } finally {
    await fileIo.close(file);
  }
}
