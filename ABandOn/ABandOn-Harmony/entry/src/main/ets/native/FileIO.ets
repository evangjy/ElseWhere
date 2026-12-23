import { common } from '@kit.AbilityKit';
import { fileIo as fs, fileUri, picker } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { systemShare } from '@kit.ShareKit';
import { uniformTypeDescriptor as utd } from '@kit.ArkData';

export class PickedFile {
  name: string = '';
  base64: string = '';
}

/** 系统文件选择器 / 保存 / 分享（微信等通过系统分享面板）。 */
export class FileIO {
  private ctx: common.UIAbilityContext;
  private b64: util.Base64Helper = new util.Base64Helper();

  constructor(ctx: common.UIAbilityContext) {
    this.ctx = ctx;
  }

  private nameOf(uri: string): string {
    const i: number = uri.lastIndexOf('/');
    const raw: string = i >= 0 ? uri.substring(i + 1) : uri;
    return decodeURIComponent(raw);
  }

  /** 打开：选一个乐谱 / PDF / 音频文件，返回文件名与 base64 内容 */
  async pickOne(): Promise<PickedFile | undefined> {
    const documentPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(this.ctx);
    const options: picker.DocumentSelectOptions = new picker.DocumentSelectOptions();
    options.maxSelectNumber = 1;
    const uris: Array<string> = await documentPicker.select(options);
    if (uris.length === 0) {
      return undefined;
    }
    const uri: string = uris[0];
    const file: fs.File = fs.openSync(uri, fs.OpenMode.READ_ONLY);
    try {
      const st: fs.Stat = fs.statSync(file.fd);
      const buf: ArrayBuffer = new ArrayBuffer(st.size);
      const count: number = fs.readSync(file.fd, buf);
      const out: PickedFile = new PickedFile();
      out.name = this.nameOf(uri);
      out.base64 = this.b64.encodeToStringSync(new Uint8Array(buf, 0, count));
      return out;
    } finally {
      fs.closeSync(file);
    }
  }

  /** 保存到本地：弹出系统“保存”面板 */
  async saveAs(name: string, base64: string): Promise<boolean> {
    const documentPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(this.ctx);
    const options: picker.DocumentSaveOptions = new picker.DocumentSaveOptions();
    options.newFileNames = [name];
    const uris: Array<string> = await documentPicker.save(options);
    if (uris.length === 0) {
      return false;
    }
    this.writeFile(uris[0], base64);
    return true;
  }

  /** 分享：先写到缓存目录，再调起系统分享面板 */
  async share(name: string, base64: string): Promise<void> {
    const sanitized: string = name.replace(/[\\/:]/g, '_').trim();
    const safeName: string = !sanitized || sanitized === '.' || sanitized === '..' ? 'score' : sanitized;
    const folder: string = this.ctx.cacheDir + '/share-' + util.generateRandomUUID();
    fs.mkdirSync(folder);
    const path: string = folder + '/' + safeName;
    this.writeFile(path, base64);
    const uri: string = fileUri.getUriFromPath(path);
    const isPdf: boolean = name.toLowerCase().endsWith('.pdf');
    const data: systemShare.SharedData = new systemShare.SharedData({
      utd: isPdf ? utd.UniformDataType.PDF : utd.UniformDataType.FILE,
      uri: uri,
      title: name
    });
    const controller: systemShare.ShareController = new systemShare.ShareController(data);
    await controller.show(this.ctx, {
      selectionMode: systemShare.SelectionMode.SINGLE,
      previewMode: systemShare.SharePreviewMode.DEFAULT
    });
  }

  private writeFile(path: string, base64: string): void {
    const bytes: Uint8Array = this.b64.decodeSync(base64);
    const file: fs.File = fs.openSync(path, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
    try {
      const data = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer;
      const count = fs.writeSync(file.fd, data);
      if (count !== bytes.byteLength) {
        throw new Error('文件未完整写入');
      }
    } finally {
      fs.closeSync(file);
    }
  }
}
