/**
 * WebDAV 备份配置模型（无账号；备份走用户自己的 WebDAV 服务账号）
 *
 * 两套备份并存：
 * 1) 旧整包备份 jianyue-backup.json（历史兼容，页面保留入口）
 * 2) 新分步备份：小说文件逐本上传 + jianyue-progress.json + jianyue-bookmarks.json + jianyue-index.json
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

  /** 旧整包备份文件名（历史兼容） */
  static backupFileName(): string {
    return 'jianyue-backup.json';
  }

  /** 旧整包备份完整路径（历史兼容） */
  backupPath(): string {
    return this.remoteFilePath(WebDavConfig.backupFileName());
  }

  /** 进度汇总文件名 */
  static progressFileName(): string {
    return 'jianyue-progress.json';
  }

  /** 书签汇总文件名 */
  static bookmarksFileName(): string {
    return 'jianyue-bookmarks.json';
  }

  /** 远程文件索引文件名 */
  static indexFileName(): string {
    return 'jianyue-index.json';
  }

  /** 拼接远程目录下某个文件的完整路径 */
  remoteFilePath(name: string): string {
    const base: string = this.remoteDir.endsWith('/') ? this.remoteDir : this.remoteDir + '/';
    return base + name;
  }

  /**
   * 从持久化 JSON 恢复为真正的类实例。
   * JSON.parse() 得到的纯数据对象不含 isConfigured()/remoteFilePath() 原型方法，
   * 必须逐字段拷回新实例，否则调用方法时会崩溃。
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

/** 旧整包备份内容（历史兼容） */
export interface BackupPayload {
  version: number;
  exportedAt: number;
  books: string;      // Book[] 的 JSON 字符串
  bookmarks: string;  // Bookmark[] 的 JSON 字符串
  settings: string;   // 排版设置的 JSON 字符串
}

/** 远程文件索引条目：用文件名+大小判定一致性 */
export interface RemoteFileEntry {
  name: string;
  size: number;
}

/** 远程文件索引内容 */
export interface RemoteIndex {
  version: number;
  files: RemoteFileEntry[];
}

/** 单本书的阅读进度（以文件名为匹配键，跨设备稳定） */
export interface ProgressEntry {
  fileName: string;
  progress: number;
  lastChapter: number;
  lastOffset: number;
  lastReadAt: number;
  pinned: boolean;
}

/** 进度汇总文件 */
export interface ProgressPayload {
  version: number;
  items: ProgressEntry[];
}

/** 单条书签（以文件名为匹配键） */
export interface BookmarkEntry {
  id: string;
  fileName: string;
  chapterIndex: number;
  charOffset: number;
  excerpt: string;
  createdAt: number;
}

/** 书签汇总文件 */
export interface BookmarkPayload {
  version: number;
  items: BookmarkEntry[];
}

/** 一次同步的统计结果（展示在页面） */
export interface SyncResult {
  uploadedFiles: number;
  skippedFiles: number;
  downloadedFiles: number;
  progressUpdated: number;
  bookmarkUpdated: number;
  failed: number;
}
