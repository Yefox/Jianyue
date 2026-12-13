import http from '@ohos.net.http';
import util from '@ohos.util';
import hilog from '@ohos.hilog';
import {
  WebDavConfig, BackupPayload, RemoteIndex, RemoteFileEntry,
  ProgressPayload, BookmarkPayload
} from '../model/WebDavConfig';

const DOMAIN: number = 0x5A17;
const TAG: string = 'WebDavService';

/**
 * WebDAV 传输层
 * 基于 @ohos.net.http 的 GET / PUT / HEAD。
 * 注意：鸿蒙 http.RequestMethod 不支持 PROPFIND，无法标准列目录；
 * 目录发现走「自建索引 jianyue-index.json」为主、「目录 HTML 解析」为辅。
 */
export class WebDavService {

  /** 生成 Basic Auth 头 */
  private static authHeader(config: WebDavConfig): string {
    const credentials: string = `${config.username}:${config.password}`;
    const encoder = new util.TextEncoder();
    const bytes: Uint8Array = encoder.encode(credentials);
    const helper = new util.Base64Helper();
    const encoded: string = helper.encodeToStringSync(bytes);
    return `Basic ${encoded}`;
  }

  /** 规范化 URL：base + 相对文件名 */
  private static normalizeUrl(baseUrl: string, remotePath: string): string {
    const base: string = baseUrl.endsWith('/') ? baseUrl : baseUrl + '/';
    const path: string = remotePath.startsWith('/') ? remotePath.substring(1) : remotePath;
    return base + WebDavService.encodePath(path);
  }

  /** 对路径中的中文/空格做转义，保留 / 分隔符 */
  private static encodePath(path: string): string {
    const parts: string[] = path.split('/');
    for (let i: number = 0; i < parts.length; i++) {
      parts[i] = encodeURIComponent(parts[i]);
    }
    return parts.join('/');
  }

  private static ok(code: number): boolean {
    return code >= 200 && code < 300;
  }

  /** 从响应头读取 Content-Length（头 key 大小写不敏感） */
  private static contentLength(header: Object): number {
    const obj: Record<string, Object> = header as Record<string, Object>;
    const keys: string[] = Object.keys(obj);
    for (const key of keys) {
      if (key.toLowerCase() === 'content-length') {
        const raw: Object = obj[key];
        const n: number = Number.parseInt(String(raw), 10);
        return Number.isNaN(n) ? -1 : n;
      }
    }
    return -1;
  }

  // ==================== 旧整包备份（历史兼容） ====================

  /** 上传整包备份（PUT JSON） */
  static async upload(config: WebDavConfig, payload: BackupPayload): Promise<boolean> {
    if (!config.isConfigured()) {
      return false;
    }
    const url: string = WebDavService.normalizeUrl(config.serverUrl, config.backupPath());
    const request = http.createHttp();
    try {
      const response: http.HttpResponse = await request.request(url, {
        method: http.RequestMethod.PUT,
        header: {
          'Authorization': WebDavService.authHeader(config),
          'Content-Type': 'application/json; charset=utf-8'
        },
        extraData: JSON.stringify(payload),
        connectTimeout: 15000,
        readTimeout: 15000
      });
      return WebDavService.ok(response.responseCode as number);
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'legacy upload failed');
      return false;
    } finally {
      request.destroy();
    }
  }

  /** 下载整包备份（GET JSON） */
  static async download(config: WebDavConfig): Promise<BackupPayload | null> {
    if (!config.isConfigured()) {
      return null;
    }
    const url: string = WebDavService.normalizeUrl(config.serverUrl, config.backupPath());
    const request = http.createHttp();
    try {
      const response: http.HttpResponse = await request.request(url, {
        method: http.RequestMethod.GET,
        header: { 'Authorization': WebDavService.authHeader(config) },
        connectTimeout: 15000,
        readTimeout: 15000,
        expectDataType: http.HttpDataType.STRING
      });
      if (!WebDavService.ok(response.responseCode as number)) {
        return null;
      }
      return JSON.parse(response.result as string) as BackupPayload;
    } catch (err) {
      return null;
    } finally {
      request.destroy();
    }
  }

  // ==================== 新分步备份：二进制文件 ====================

  /** 上传单个二进制文件（小说文件 PUT） */
  static async uploadFile(config: WebDavConfig, fileName: string, data: ArrayBuffer): Promise<boolean> {
    if (!config.isConfigured()) {
      return false;
    }
    const url: string = WebDavService.normalizeUrl(config.serverUrl, config.remoteFilePath(fileName));
    const request = http.createHttp();
    try {
      const response: http.HttpResponse = await request.request(url, {
        method: http.RequestMethod.PUT,
        header: {
          'Authorization': WebDavService.authHeader(config),
          'Content-Type': 'application/octet-stream'
        },
        extraData: data,
        connectTimeout: 30000,
        readTimeout: 30000
      });
      return WebDavService.ok(response.responseCode as number);
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'uploadFile failed: %{public}s', fileName);
      return false;
    } finally {
      request.destroy();
    }
  }

  /** 上传 JSON 数据（进度/书签/索引） */
  static async uploadJson(config: WebDavConfig, fileName: string, json: string): Promise<boolean> {
    if (!config.isConfigured()) {
      return false;
    }
    const url: string = WebDavService.normalizeUrl(config.serverUrl, config.remoteFilePath(fileName));
    const request = http.createHttp();
    try {
      const response: http.HttpResponse = await request.request(url, {
        method: http.RequestMethod.PUT,
        header: {
          'Authorization': WebDavService.authHeader(config),
          'Content-Type': 'application/json; charset=utf-8'
        },
        extraData: json,
        connectTimeout: 15000,
        readTimeout: 15000
      });
      return WebDavService.ok(response.responseCode as number);
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'uploadJson failed: %{public}s', fileName);
      return false;
    } finally {
      request.destroy();
    }
  }

  /** 下载单个二进制文件；失败返回 null */
  static async downloadFile(config: WebDavConfig, fileName: string): Promise<ArrayBuffer | null> {
    if (!config.isConfigured()) {
      return null;
    }
    const url: string = WebDavService.normalizeUrl(config.serverUrl, config.remoteFilePath(fileName));
    const request = http.createHttp();
    try {
      const response: http.HttpResponse = await request.request(url, {
        method: http.RequestMethod.GET,
        header: { 'Authorization': WebDavService.authHeader(config) },
        connectTimeout: 30000,
        readTimeout: 30000,
        expectDataType: http.HttpDataType.ARRAY_BUFFER
      });
      if (!WebDavService.ok(response.responseCode as number)) {
        return null;
      }
      return response.result as ArrayBuffer;
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'downloadFile failed: %{public}s', fileName);
      return null;
    } finally {
      request.destroy();
    }
  }

  /** 下载 JSON 文件；失败返回 null */
  static async downloadJson(config: WebDavConfig, fileName: string): Promise<string | null> {
    if (!config.isConfigured()) {
      return null;
    }
    const url: string = WebDavService.normalizeUrl(config.serverUrl, config.remoteFilePath(fileName));
    const request = http.createHttp();
    try {
      const response: http.HttpResponse = await request.request(url, {
        method: http.RequestMethod.GET,
        header: { 'Authorization': WebDavService.authHeader(config) },
        connectTimeout: 15000,
        readTimeout: 15000,
        expectDataType: http.HttpDataType.STRING
      });
      if (!WebDavService.ok(response.responseCode as number)) {
        return null;
      }
      return response.result as string;
    } catch (err) {
      return null;
    } finally {
      request.destroy();
    }
  }

  /**
   * HEAD 探测远程文件是否存在及其大小（用于一致性判定的预筛选）。
   * 部分 WebDAV 服务不支持 HEAD 或不返回 Content-Length，此时 size 为 -1，
   * 上层可退回到「索引里的 size」或「直接下载比对」。
   */
  static async headFile(config: WebDavConfig, fileName: string): Promise<RemoteFileEntry | null> {
    if (!config.isConfigured()) {
      return null;
    }
    const url: string = WebDavService.normalizeUrl(config.serverUrl, config.remoteFilePath(fileName));
    const request = http.createHttp();
    try {
      const response: http.HttpResponse = await request.request(url, {
        method: http.RequestMethod.HEAD,
        header: { 'Authorization': WebDavService.authHeader(config) },
        connectTimeout: 10000,
        readTimeout: 10000
      });
      if (!WebDavService.ok(response.responseCode as number)) {
        return null;
      }
      const entry: RemoteFileEntry = {
        name: fileName,
        size: WebDavService.contentLength(response.header)
      };
      return entry;
    } catch (err) {
      return null;
    } finally {
      request.destroy();
    }
  }

  /** 读取远程索引 jianyue-index.json */
  static async readIndex(config: WebDavConfig): Promise<RemoteIndex | null> {
    const json: string | null = await WebDavService.downloadJson(config, WebDavConfig.indexFileName());
    if (!json) {
      return null;
    }
    try {
      return JSON.parse(json) as RemoteIndex;
    } catch (err) {
      return null;
    }
  }

  /** 读取远程进度汇总 */
  static async readProgress(config: WebDavConfig): Promise<ProgressPayload | null> {
    const json: string | null = await WebDavService.downloadJson(config, WebDavConfig.progressFileName());
    if (!json) {
      return null;
    }
    try {
      return JSON.parse(json) as ProgressPayload;
    } catch (err) {
      return null;
    }
  }

  /** 读取远程书签汇总 */
  static async readBookmarks(config: WebDavConfig): Promise<BookmarkPayload | null> {
    const json: string | null = await WebDavService.downloadJson(config, WebDavConfig.bookmarksFileName());
    if (!json) {
      return null;
    }
    try {
      return JSON.parse(json) as BookmarkPayload;
    } catch (err) {
      return null;
    }
  }

  /**
   * 目录 HTML 扫描（兜底方案）。
   * 部分 WebDAV 服务对目录 GET 返回 HTML 索引页（含 <a href="xxx.txt">），
   * 从这里正则提取 .txt/.epub 文件名。坚果云等服务返回 403 时此方法返回空数组，
   * 上层依赖自建索引。
   */
  static async listDirectoryHtml(config: WebDavConfig): Promise<RemoteFileEntry[]> {
    if (!config.isConfigured()) {
      return [];
    }
    const base: string = config.serverUrl.endsWith('/') ? config.serverUrl : config.serverUrl + '/';
    const dir: string = config.remoteDir.startsWith('/') ? config.remoteDir.substring(1) : config.remoteDir;
    const url: string = base + dir + (dir.endsWith('/') ? '' : '/');
    const request = http.createHttp();
    try {
      const response: http.HttpResponse = await request.request(url, {
        method: http.RequestMethod.GET,
        header: { 'Authorization': WebDavService.authHeader(config) },
        connectTimeout: 15000,
        readTimeout: 15000,
        expectDataType: http.HttpDataType.STRING
      });
      if (!WebDavService.ok(response.responseCode as number)) {
        return [];
      }
      const html: string = response.result as string;
      const result: RemoteFileEntry[] = [];
      const seen: Set<string> = new Set<string>();
      // 匹配 href 属性中的文件名（支持相对/绝对路径，忽略查询串与锚点）
      const re: RegExp = /href\s*=\s*["']([^"']+)["']/gi;
      let match: RegExpExecArray | null = re.exec(html);
      while (match !== null) {
        let href: string = match[1];
        const q: number = href.indexOf('?');
        if (q >= 0) { href = href.substring(0, q); }
        const hash: number = href.indexOf('#');
        if (hash >= 0) { href = href.substring(0, hash); }
        let name: string = decodeURIComponent(href.substring(href.lastIndexOf('/') + 1));
        const lower: string = name.toLowerCase();
        if ((lower.endsWith('.txt') || lower.endsWith('.epub')) && !seen.has(name)) {
          seen.add(name);
          result.push({ name: name, size: -1 });
        }
        match = re.exec(html);
      }
      return result;
    } catch (err) {
      return [];
    } finally {
      request.destroy();
    }
  }

  /**
   * 列出远程所有可同步文件（供 UI 勾选下载）。
   * 优先读自建索引；索引为空时退回目录 HTML 解析。
   * 返回的 size 为 -1 表示未知（HTML 来源），下载前可再 HEAD 补测。
   */
  static async listRemoteFiles(config: WebDavConfig): Promise<RemoteFileEntry[]> {
    if (!config.isConfigured()) {
      return [];
    }
    const fileMap: Map<string, number> = new Map<string, number>();
    const index: RemoteIndex | null = await WebDavService.readIndex(config);
    if (index && index.files) {
      for (const entry of index.files) {
        fileMap.set(entry.name, entry.size);
      }
    }
    if (fileMap.size === 0) {
      const htmlFiles: RemoteFileEntry[] = await WebDavService.listDirectoryHtml(config);
      for (const entry of htmlFiles) {
        if (!fileMap.has(entry.name)) {
          fileMap.set(entry.name, entry.size);
        }
      }
    }
    const result: RemoteFileEntry[] = [];
    for (const entry of fileMap.entries()) {
      result.push({ name: entry[0], size: entry[1] });
    }
    result.sort((a: RemoteFileEntry, b: RemoteFileEntry): number => a.name.localeCompare(b.name));
    return result;
  }

  /** 检查远程备份是否存在（HEAD，历史入口保留） */
  static async exists(config: WebDavConfig): Promise<boolean> {
    const entry: RemoteFileEntry | null = await WebDavService.headFile(config, WebDavConfig.backupFileName());
    return entry !== null;
  }

  /** 测试连接（GET 根目录） */
  static async testConnection(config: WebDavConfig): Promise<boolean> {
    if (config.serverUrl.length === 0) {
      return false;
    }
    const request = http.createHttp();
    try {
      const response: http.HttpResponse = await request.request(config.serverUrl, {
        method: http.RequestMethod.GET,
        header: { 'Authorization': WebDavService.authHeader(config) },
        connectTimeout: 10000,
        readTimeout: 10000
      });
      const code: number = response.responseCode as number;
      return code >= 200 && code < 400;
    } catch (err) {
      return false;
    } finally {
      request.destroy();
    }
  }
}
