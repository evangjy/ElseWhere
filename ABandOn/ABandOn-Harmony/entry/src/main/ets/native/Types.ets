// 网页 ⇄ 原生 的消息格式（与 iPad 版的 WKScriptMessage 完全对应）
export interface Msg {
  op?: string;       // open | save | share | lib | rec | ready
  cmd?: string;      // lib / rec 的子命令
  cb?: number;       // 回调编号
  path?: string;
  dir?: string;
  name?: string;
  data?: string;     // base64
  dest?: string;
  newName?: string;
  deviceId?: string;
  on?: boolean;
}

export class ErrBox {
  err: string;
  constructor(err: string) {
    this.err = err;
  }
}

export class ResultBox {
  v: Object;
  constructor(v: Object) {
    this.v = v;
  }
}

export class LibEntry {
  name: string = '';
  dir: boolean = false;
  size: number = 0;
  created: number = 0;
}

export class DeviceInfo {
  id: string = 'default';
  name: string = '系统默认输入（接入 USB 声卡后自动使用）';
}
