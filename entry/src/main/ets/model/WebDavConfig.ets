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
}

/** 备份内容（上传的 JSON 结构） */
export interface BackupPayload {
  version: number;
  exportedAt: number;
  books: string;      // Book[] 的 JSON 字符串
  bookmarks: string;  // Bookmark[] 的 JSON 字符串
  settings: string;   // 排版设置的 JSON 字符串
}
