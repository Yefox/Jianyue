import http from '@ohos.net.http';
import util from '@ohos.util';
import hilog from '@ohos.hilog';
import { WebDavConfig, BackupPayload } from '../model/WebDavConfig';

const DOMAIN: number = 0x5A17;
const TAG: string = 'WebDavService';

/**
 * WebDAV 备份服务（首期唯一备份方案）
 * 通过 @ohos.net.http 实现 WebDAV 的 PROPFIND / GET / PUT
 * - 上传备份：PUT 一个 JSON 文件
 * - 下载恢复：GET 该 JSON 文件
 * - PROPFIND：检查远程文件是否存在（可选）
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

  /** 规范化远程 URL */
  private static normalizeUrl(baseUrl: string, remotePath: string): string {
    const base: string = baseUrl.endsWith('/') ? baseUrl : baseUrl + '/';
    const path: string = remotePath.startsWith('/') ? remotePath.substring(1) : remotePath;
    return base + path;
  }

  /**
   * 上传备份（PUT）
   * @param payload 备份数据
   * @returns 是否成功
   */
  static async upload(config: WebDavConfig, payload: BackupPayload): Promise<boolean> {
    if (!config.isConfigured()) {
      hilog.error(DOMAIN, TAG, 'WebDAV not configured');
      return false;
    }
    const url: string = WebDavService.normalizeUrl(config.serverUrl, config.backupPath());
    const body: string = JSON.stringify(payload);

    const request = http.createHttp();
    try {
      const response: http.HttpResponse = await request.request(url, {
        method: http.RequestMethod.PUT,
        header: {
          'Authorization': WebDavService.authHeader(config),
          'Content-Type': 'application/json; charset=utf-8'
        },
        extraData: body,
        connectTimeout: 15000,
        readTimeout: 15000
      });
      const ok: boolean = response.responseCode >= 200 && response.responseCode < 300;
      hilog.info(DOMAIN, TAG, 'upload responseCode=%{public}d', response.responseCode);
      return ok;
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'upload failed');
      return false;
    } finally {
      request.destroy();
    }
  }

  /**
   * 下载恢复（GET）
   * @returns 备份数据，失败返回 null
   */
  static async download(config: WebDavConfig): Promise<BackupPayload | null> {
    if (!config.isConfigured()) {
      return null;
    }
    const url: string = WebDavService.normalizeUrl(config.serverUrl, config.backupPath());
    const request = http.createHttp();
    try {
      const response: http.HttpResponse = await request.request(url, {
        method: http.RequestMethod.GET,
        header: {
          'Authorization': WebDavService.authHeader(config)
        },
        connectTimeout: 15000,
        readTimeout: 15000,
        expectDataType: http.HttpDataType.STRING
      });
      if (response.responseCode < 200 || response.responseCode >= 300) {
        hilog.error(DOMAIN, TAG, 'download responseCode=%{public}d', response.responseCode);
        return null;
      }
      const result: string = response.result as string;
      return JSON.parse(result) as BackupPayload;
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'download failed');
      return null;
    } finally {
      request.destroy();
    }
  }

  /**
   * 检查远程备份是否存在（HEAD）
   * 鸿蒙 HTTP 模块不支持 PROPFIND，改用标准 HEAD 请求探测文件存在性。
   * 部分 WebDAV 服务对 HEAD 支持不一致，失败时返回 false 但可继续尝试下载
   */
  static async exists(config: WebDavConfig): Promise<boolean> {
    if (!config.isConfigured()) {
      return false;
    }
    const url: string = WebDavService.normalizeUrl(config.serverUrl, config.backupPath());
    const request = http.createHttp();
    try {
      const response: http.HttpResponse = await request.request(url, {
        method: http.RequestMethod.HEAD,
        header: {
          'Authorization': WebDavService.authHeader(config),
          'Depth': '0'
        },
        connectTimeout: 10000,
        readTimeout: 10000
      });
      return response.responseCode >= 200 && response.responseCode < 300;
    } catch (err) {
      return false;
    } finally {
      request.destroy();
    }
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
        header: {
          'Authorization': WebDavService.authHeader(config)
        },
        connectTimeout: 10000,
        readTimeout: 10000
      });
      return response.responseCode >= 200 && response.responseCode < 400;
    } catch (err) {
      return false;
    } finally {
      request.destroy();
    }
  }
}
