import { fileIo as fs } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { ErrBox, LibEntry, Msg } from './Types';

/**
 * 资料库：与 iPad 版 Library.swift 行为一致。
 * 任意层级文件夹；默认“一首曲子 = 一个同名文件夹”，里面放 gp / pdf / 录音等。
 */
export class LibraryStore {
  root: string;
  private b64: util.Base64Helper = new util.Base64Helper();

  constructor(filesDir: string) {
    this.root = filesDir + '/Library';
    this.ensureDir(this.root);
  }

  ensureDir(path: string): void {
    if (fs.accessSync(path)) {
      return;
    }
    const parts: string[] = path.split('/');
    let cur: string = '';
    for (let i = 0; i < parts.length; i++) {
      if (parts[i].length === 0) {
        continue;
      }
      cur = cur + '/' + parts[i];
      if (!fs.accessSync(cur)) {
        fs.mkdirSync(cur);
      }
    }
  }

  resolve(rel: string): string {
    const parts: string[] = rel.split('/');
    let out: string = this.root;
    for (let i = 0; i < parts.length; i++) {
      const p: string = parts[i];
      if (p.length === 0 || p === '.') {
        continue;
      }
      if (p === '..') {
        throw new Error('路径无效');
      }
      out = out + '/' + p;
    }
    return out;
  }

  relOf(abs: string): string {
    return abs.length > this.root.length ? abs.substring(this.root.length + 1) : '';
  }

  clean(s: string): string {
    return s.split('/').join('_').split(':').join('_');
  }

  parentOf(path: string): string {
    const i: number = path.lastIndexOf('/');
    return i > 0 ? path.substring(0, i) : path;
  }

  readBytes(path: string): Uint8Array {
    const st: fs.Stat = fs.statSync(path);
    const file: fs.File = fs.openSync(path, fs.OpenMode.READ_ONLY);
    const buf: ArrayBuffer = new ArrayBuffer(st.size);
    fs.readSync(file.fd, buf);
    fs.closeSync(file);
    return new Uint8Array(buf);
  }

  writeBytes(path: string, bytes: Uint8Array): void {
    this.ensureDir(this.parentOf(path));
    const file: fs.File = fs.openSync(path, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
    const buf: ArrayBuffer = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer;
    fs.writeSync(file.fd, buf);
    fs.closeSync(file);
  }

  toBase64(bytes: Uint8Array): string {
    return this.b64.encodeToStringSync(bytes);
  }

  fromBase64(s: string): Uint8Array {
    return this.b64.decodeSync(s);
  }

  list(rel: string): LibEntry[] {
    const abs: string = this.resolve(rel);
    const names: string[] = fs.listFileSync(abs);
    const out: LibEntry[] = [];
    for (let i = 0; i < names.length; i++) {
      const name: string = names[i];
      if (name.startsWith('.')) {
        continue;
      }
      const st: fs.Stat = fs.statSync(abs + '/' + name);
      const e: LibEntry = new LibEntry();
      e.name = name;
      e.dir = st.isDirectory();
      e.size = st.size;
      e.created = st.ctime * 1000;
      out.push(e);
    }
    return out;
  }

  private collectDirs(abs: string, out: string[]): void {
    const names: string[] = fs.listFileSync(abs);
    for (let i = 0; i < names.length; i++) {
      if (names[i].startsWith('.')) {
        continue;
      }
      const child: string = abs + '/' + names[i];
      if (fs.statSync(child).isDirectory()) {
        out.push(this.relOf(child));
        this.collectDirs(child, out);
      }
    }
  }

  tree(): string[] {
    const out: string[] = [''];
    this.collectDirs(this.root, out);
    out.sort();
    return out;
  }

  private removeAny(abs: string): void {
    if (fs.statSync(abs).isDirectory()) {
      fs.rmdirSync(abs);
    } else {
      fs.unlinkSync(abs);
    }
  }

  /** 与 Library.swift 的 run(cmd,args) 一一对应 */
  run(cmd: string, a: Msg): Object {
    try {
      const path: string = a.path ?? '';
      if (cmd === 'list') {
        return this.list(path);
      } else if (cmd === 'tree') {
        return this.tree();
      } else if (cmd === 'read') {
        return this.toBase64(this.readBytes(this.resolve(path)));
      } else if (cmd === 'write') {
        this.writeBytes(this.resolve(path), this.fromBase64(a.data ?? ''));
        return true;
      } else if (cmd === 'import') {
        const dir: string = a.dir ?? '';
        const name: string = this.clean(a.name ?? '未命名.gp');
        const dot: number = name.lastIndexOf('.');
        const base: string = dot > 0 ? name.substring(0, dot) : name;
        const folder: string = this.resolve(dir) + '/' + base;
        this.ensureDir(folder);
        const file: string = folder + '/' + name;
        this.writeBytes(file, this.fromBase64(a.data ?? ''));
        return this.relOf(file);
      } else if (cmd === 'mkdir') {
        this.ensureDir(this.resolve(path));
        return true;
      } else if (cmd === 'rename') {
        const src: string = this.resolve(path);
        const n: string = this.clean(a.newName ?? '');
        if (n.length === 0) {
          return new ErrBox('名称不能为空');
        }
        const dst: string = this.parentOf(src) + '/' + n;
        if (fs.accessSync(dst)) {
          return new ErrBox('已存在同名项目');
        }
        fs.renameSync(src, dst);
        return true;
      } else if (cmd === 'move') {
        const src: string = this.resolve(path);
        const destDir: string = this.resolve(a.dest ?? '');
        const base: string = src.substring(src.lastIndexOf('/') + 1);
        const dst: string = destDir + '/' + base;
        if (dst === src || dst.startsWith(src + '/')) {
          return new ErrBox('不能移动到自身内部');
        }
        if (fs.accessSync(dst)) {
          return new ErrBox('目标位置已有同名项目');
        }
        fs.renameSync(src, dst);
        return true;
      } else if (cmd === 'delete') {
        const abs: string = this.resolve(path);
        if (abs === this.root) {
          return new ErrBox('不能删除根目录');
        }
        this.removeAny(abs);
        return true;
      }
      return new ErrBox('未知命令');
    } catch (e) {
      const err: Error = e as Error;
      return new ErrBox(err.message);
    }
  }
}
