import { common } from '@kit.AbilityKit';
import { LibraryStore } from './LibraryStore';

/**
 * 用一个虚拟的 https 站点 https://abandon.local/ 提供网页资源：
 *  - /xxx           → entry/src/main/resources/rawfile/xxx（界面、alphaTab、字体、音色库、pdf.js）
 *  - /lib/<相对路径> → 资料库中的文件
 * 这样网页处于安全上下文，AudioWorklet / 录音 / fetch 都能正常工作（与 iPad 版的 abandon:// 方案等价）。
 */
export class WebAssets {
  static readonly ORIGIN: string = 'https://abandon.local';

  static isLocal(url: string): boolean {
    return url === WebAssets.ORIGIN || url.startsWith(WebAssets.ORIGIN + '/');
  }
  private ctx: common.UIAbilityContext;
  private lib: LibraryStore;
  private mimes: Map<string, string> = new Map<string, string>([
    ['html', 'text/html'], ['js', 'text/javascript'], ['css', 'text/css'], ['json', 'application/json'],
    ['woff', 'font/woff'], ['woff2', 'font/woff2'], ['otf', 'font/otf'], ['ttf', 'font/ttf'],
    ['svg', 'image/svg+xml'], ['png', 'image/png'], ['jpg', 'image/jpeg'], ['jpeg', 'image/jpeg'],
    ['pdf', 'application/pdf'], ['wav', 'audio/wav'], ['mp3', 'audio/mpeg'], ['sf2', 'application/octet-stream']
  ]);

  constructor(ctx: common.UIAbilityContext, lib: LibraryStore) {
    this.ctx = ctx;
    this.lib = lib;
  }

  private mimeOf(path: string): string {
    const dot: number = path.lastIndexOf('.');
    const ext: string = dot >= 0 ? path.substring(dot + 1).toLowerCase() : '';
    const m: string | undefined = this.mimes.get(ext);
    return m === undefined ? 'application/octet-stream' : m;
  }

  private cleanPath(url: string): string {
    let p: string = url.substring(WebAssets.ORIGIN.length);
    const q: number = p.indexOf('?');
    if (q >= 0) {
      p = p.substring(0, q);
    }
    const h: number = p.indexOf('#');
    if (h >= 0) {
      p = p.substring(0, h);
    }
    p = decodeURIComponent(p);
    if (p.length === 0 || p === '/') {
      p = '/index.html';
    }
    return p;
  }

  handle(url: string): WebResourceResponse {
    const response: WebResourceResponse = new WebResourceResponse();
    if (!WebAssets.isLocal(url)) {
      response.setResponseCode(404);
      response.setReasonMessage('Not Found');
      return response;
    }
    try {
      const path: string = this.cleanPath(url);
      let bytes: Uint8Array;
      if (path.startsWith('/lib/')) {
        bytes = this.lib.readBytes(this.lib.resolve(path.substring(5)));
      } else {
        bytes = this.ctx.resourceManager.getRawFileContentSync(path.substring(1));
      }
      response.setResponseData(bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer);
      response.setResponseMimeType(this.mimeOf(path));
      response.setResponseEncoding('utf-8');
      response.setResponseCode(200);
      response.setReasonMessage('OK');
      response.setResponseHeader([{ headerKey: 'Access-Control-Allow-Origin', headerValue: '*' }]);
    } catch (e) {
      response.setResponseCode(404);
      response.setReasonMessage('Not Found');
    }
    return response;
  }
}
