import { audio } from '@kit.AudioKit';
import { abilityAccessCtrl, common } from '@kit.AbilityKit';
import { LibraryStore } from './LibraryStore';
import { DeviceInfo, ErrBox, Msg } from './Types';

/**
 * 录音：从系统默认输入（USB 声卡接入后会自动成为输入）采集 1 声道 16-bit WAV，并给出电平。
 * 与 iPad 版 Recorder.swift 的命令一致：devices / meter / start / stop / read / save / discard。
 */
export class Recorder {
  onLevel: (peak: number) => void = (peak: number): void => {};
  private ctx: common.UIAbilityContext;
  private lib: LibraryStore;
  private capturer: audio.AudioCapturer | undefined = undefined;
  private recording: boolean = false;
  private chunks: Uint8Array[] = [];
  private total: number = 0;
  private rate: number = 48000;
  private lastWav: Uint8Array | undefined = undefined;
  private tick: number = 0;

  constructor(ctx: common.UIAbilityContext, lib: LibraryStore) {
    this.ctx = ctx;
    this.lib = lib;
  }

  private async requestPermission(): Promise<boolean> {
    const mgr: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
    const res = await mgr.requestPermissionsFromUser(this.ctx, ['ohos.permission.MICROPHONE']);
    return res.authResults.length > 0 && res.authResults[0] === 0;
  }

  private onData(buf: ArrayBuffer): void {
    const samples: Int16Array = new Int16Array(buf.slice(0, buf.byteLength - (buf.byteLength % 2)));
    let peak: number = 0;
    for (let i = 0; i < samples.length; i++) {
      const v: number = Math.abs(samples[i]);
      if (v > peak) {
        peak = v;
      }
    }
    if (this.recording) {
      this.chunks.push(new Uint8Array(buf.slice(0)));
      this.total += buf.byteLength;
    }
    this.tick++;
    if (this.tick % 2 === 0) {
      this.onLevel(peak / 32768);
    }
  }

  private async startCapturer(): Promise<string> {
    if (this.capturer !== undefined) {
      return '';
    }
    if (!(await this.requestPermission())) {
      return '没有麦克风权限：请在 设置 > 隐私和安全 里允许 ABandOn 使用麦克风';
    }
    const streamInfo: audio.AudioStreamInfo = {
      samplingRate: audio.AudioSamplingRate.SAMPLE_RATE_48000,
      channels: audio.AudioChannel.CHANNEL_1,
      sampleFormat: audio.AudioSampleFormat.SAMPLE_FORMAT_S16LE,
      encodingType: audio.AudioEncodingType.ENCODING_TYPE_RAW
    };
    const info: audio.AudioCapturerInfo = { source: audio.SourceType.SOURCE_TYPE_MIC, capturerFlags: 0 };
    const options: audio.AudioCapturerOptions = { streamInfo: streamInfo, capturerInfo: info };
    const cap: audio.AudioCapturer = await audio.createAudioCapturer(options);
    cap.on('readData', (buffer: ArrayBuffer): void => {
      this.onData(buffer);
    });
    await cap.start();
    this.capturer = cap;
    return '';
  }

  private async stopCapturer(): Promise<void> {
    const cap: audio.AudioCapturer | undefined = this.capturer;
    this.capturer = undefined;
    if (cap !== undefined) {
      try {
        await cap.stop();
      } catch (e) {
        console.warn('Unable to stop audio input');
      } finally {
        await cap.release();
      }
    }
  }

  private buildWav(): Uint8Array {
    const dataLen: number = this.total;
    const out: Uint8Array = new Uint8Array(44 + dataLen);
    const view: DataView = new DataView(out.buffer);
    const writeStr = (off: number, s: string): void => {
      for (let i = 0; i < s.length; i++) {
        view.setUint8(off + i, s.charCodeAt(i));
      }
    };
    writeStr(0, 'RIFF');
    view.setUint32(4, 36 + dataLen, true);
    writeStr(8, 'WAVE');
    writeStr(12, 'fmt ');
    view.setUint32(16, 16, true);
    view.setUint16(20, 1, true);
    view.setUint16(22, 1, true);
    view.setUint32(24, this.rate, true);
    view.setUint32(28, this.rate * 2, true);
    view.setUint16(32, 2, true);
    view.setUint16(34, 16, true);
    writeStr(36, 'data');
    view.setUint32(40, dataLen, true);
    let off: number = 44;
    for (let i = 0; i < this.chunks.length; i++) {
      out.set(this.chunks[i], off);
      off += this.chunks[i].length;
    }
    return out;
  }

  async handle(cmd: string, a: Msg, done: (v: Object) => void): Promise<void> {
    try {
      if (cmd === 'devices') {
        done([new DeviceInfo()]);
      } else if (cmd === 'meter') {
        if (a.on === true) {
          const err: string = await this.startCapturer();
          done(err.length > 0 ? new ErrBox(err) : true);
        } else {
          if (!this.recording) {
            await this.stopCapturer();
          }
          done(true);
        }
      } else if (cmd === 'start') {
        const err: string = await this.startCapturer();
        if (err.length > 0) {
          done(new ErrBox(err));
          return;
        }
        this.chunks = [];
        this.total = 0;
        this.recording = true;
        done(true);
      } else if (cmd === 'stop') {
        this.recording = false;
        const seconds: number = this.total / 2 / this.rate;
        this.lastWav = this.buildWav();
        this.chunks = [];
        this.total = 0;
        await this.stopCapturer();
        const r: Record<string, Object> = { 'ok': true, 'dur': seconds };
        done(r);
      } else if (cmd === 'read') {
        if (this.lastWav === undefined) {
          done(new ErrBox('没有录音文件'));
        } else {
          done(this.lib.toBase64(this.lastWav));
        }
      } else if (cmd === 'save') {
        if (this.lastWav === undefined) {
          done(new ErrBox('没有录音文件'));
        } else {
          const dest: string = this.lib.resolve(a.path ?? '');
          this.lib.writeBytes(dest, this.lastWav);
          done(this.lib.relOf(dest));
        }
      } else if (cmd === 'discard') {
        this.lastWav = undefined;
        done(true);
      } else {
        done(new ErrBox('未知命令'));
      }
    } catch (e) {
      const err: Error = e as Error;
      done(new ErrBox(err.message));
    }
  }
}
