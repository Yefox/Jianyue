/**
 * WebDAV 备份配置模型（首期唯一的备份方案）
 * 无 App 账号；备份走用户自己的 WebDAV 服务账号
 */
export class WebDavConfig {
  /** 服务器地址，如 https://dav.jianguoyun.com/dav/ */
  serverUrl: string = '';
  /** 账号 */
  username: string = '';
  /** 应用密码（不是登录密码） */
  password: string = '';
  /** 远程备份目录 */
  remoteDir: string = '/jianyue-backup';
  /** 是否配置完整 */
  isConfigured(): boolean {
    return this.serverUrl.length > 0 && this.username.length > 0 && this.password.length > 0;
  }

  /** 备份文件名 */
  static backupFileName(): string {
    return 'jianyue-backup.json';
  }

  /** 完整备份路径 */
  backupPath(): string {
    const base: string = this.remoteDir.endsWith('/') ? this.remoteDir : this.remoteDir + '/';
    return base + WebDavConfig.backupFileName();
  }

  /**
   * 从持久化 JSON 恢复为真正的类实例。
   * JSON.parse() 得到的纯数据对象不含 isConfigured()/backupPath() 原型方法，
   * 必须逐字段拷回新实例，否则 WebDAV 页面调用方法时会崩溃。
   */
  static fromJson(json: string): WebDavConfig {
    const result: WebDavConfig = new WebDavConfig();
    if (json.length === 0) {
      return result;
    }
    try {
      const raw: WebDavConfig = JSON.parse(json) as WebDavConfig;
      if (typeof raw.serverUrl === 'string') { result.serverUrl = raw.serverUrl; }
      if (typeof raw.username === 'string') { result.username = raw.username; }
      if (typeof raw.password === 'string') { result.password = raw.password; }
      if (typeof raw.remoteDir === 'string') { result.remoteDir = raw.remoteDir; }
    } catch (err) {
      // 数据损坏时保留默认值
    }
    return result;
  }
}

/** 备份内容（上传的 JSON 结构） */
export interface BackupPayload {
  version: number;
  exportedAt: number;
  books: string;      // Book[] 的 JSON 字符串
  bookmarks: string;  // Bookmark[] 的 JSON 字符串
  settings: string;   // 排版设置的 JSON 字符串
}
