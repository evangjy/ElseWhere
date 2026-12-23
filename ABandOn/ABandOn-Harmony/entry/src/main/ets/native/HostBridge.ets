import { common } from '@kit.AbilityKit';
import { webview } from '@kit.ArkWeb';
import { FileIO, PickedFile } from './FileIO';
import { LibraryStore } from './LibraryStore';
import { Recorder } from './Recorder';
import { Msg, ResultBox } from './Types';

/**
 * 网页里通过 hostBridge.postMessage(JSON字符串) 调用；
 * 原生结果通过 controller.runJavaScript 回到网页（网页端入口：__hostCall / onOpen / recLevel）。
 */
export class HostBridge {
  library: LibraryStore;
  private ctx: common.UIAbilityContext;
  private controller: webview.WebviewController;
  private io: FileIO;
  private recorder: Recorder;
  private pendingCallbacks: Promise<void> = Promise.resolve();
  private pendingRecorderCommands: Promise<void> = Promise.resolve();

  constructor(ctx: common.UIAbilityContext, controller: webview.WebviewController) {
    this.ctx = ctx;
    this.controller = controller;
    this.library = new LibraryStore(ctx.filesDir);
    this.io = new FileIO(ctx);
    this.recorder = new Recorder(ctx, this.library);
    this.recorder.onLevel = (peak: number): void => {
      this.callJs('recLevel', [peak]);
    };
  }

  /** 供网页调用 */
  postMessage(json: string): void {
    let m: Msg;
    try {
      m = JSON.parse(json) as Msg;
    } catch (e) {
      return;
    }
    if (!m || typeof m !== 'object') {
      return;
    }
    const op: string = m.op ?? '';
    const cb: number = m.cb ?? 0;
    if (op === 'lib') {
      const r: Object = this.library.run(m.cmd ?? '', m);
      this.callJs('libResult', [cb, new ResultBox(r)]);
    } else if (op === 'rec') {
      this.pendingRecorderCommands = this.pendingRecorderCommands.then(async (): Promise<void> => {
        await this.recorder.handle(m.cmd ?? '', m, (v: Object): void => {
          this.callJs('libResult', [cb, new ResultBox(v)]);
        });
      });
    } else if (op === 'open') {
      this.io.pickOne().then((f: PickedFile | undefined): void => {
        if (f !== undefined) {
          this.callJs('onOpen', [f.name, f.base64]);
        }
      }).catch((e: Error): void => {
        this.callJs('uiAlert', ['无法打开文件：' + e.message]);
      });
    } else if (op === 'save') {
      this.io.saveAs(m.name ?? 'score.gp', m.data ?? '').catch((e: Error): void => {
        this.callJs('uiAlert', ['无法保存文件：' + e.message]);
      });
    } else if (op === 'share') {
      this.io.share(m.name ?? 'score', m.data ?? '').catch((e: Error): void => {
        this.callJs('uiAlert', ['无法分享文件：' + e.message]);
      });
    }
  }

  /** 调用网页里的函数；数据很大时先分块写入 window.__hb，再一次性交给 __hostCall */
  private callJs(fn: string, args: Object[]): void {
    this.pendingCallbacks = this.pendingCallbacks.then((): Promise<void> => this.sendJs(fn, args));
  }

  private async sendJs(fn: string, args: Object[]): Promise<void> {
    try {
      const json: string = JSON.stringify(args);
      const limit: number = 200000;
      if (json.length <= limit) {
        await this.controller.runJavaScript('window.__hostCall(' + JSON.stringify(fn) + ',' + JSON.stringify(json) + ')');
        return;
      }
      await this.controller.runJavaScript("window.__hb=''");
      for (let i = 0; i < json.length; i += limit) {
        await this.controller.runJavaScript('window.__hb+=' + JSON.stringify(json.substring(i, i + limit)));
      }
      await this.controller.runJavaScript('window.__hostCall(' + JSON.stringify(fn) + ',window.__hb)');
    } catch (e) {
      const err: Error = e as Error;
      console.error('callJs failed: ' + err.message);
    }
  }
}
