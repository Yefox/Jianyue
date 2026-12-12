import dataPreferences from '@ohos.data.preferences';
import common from '@ohos.app.ability.common';
import hilog from '@ohos.hilog';
import { Book } from '../model/Book';
import { Bookmark } from '../model/Bookmark';
import { ReaderSettings } from '../model/ReaderSettings';
import { WebDavConfig } from '../model/WebDavConfig';

const DOMAIN: number = 0x5A17;
const TAG: string = 'ReaderPreferences';
const STORE_NAME: string = 'jianyue_prefs';

const KEY_BOOKS: string = 'books';
const KEY_BOOKMARKS: string = 'bookmarks';
const KEY_SETTINGS: string = 'settings';
const KEY_WEBDAV: string = 'webdav';

/**
 * 本地偏好持久化服务（无账号、无云端，数据存本地）
 * 书架、书签、排版设置、WebDAV 配置全部存 preferences
 */
export class ReaderPreferences {
  private static preferences: dataPreferences.Preferences | null = null;

  static init(context: common.Context): void {
    if (ReaderPreferences.preferences) {
      return;
    }
    dataPreferences.getPreferences(context, STORE_NAME)
      .then((pref: dataPreferences.Preferences) => {
        ReaderPreferences.preferences = pref;
        hilog.info(DOMAIN, TAG, 'preferences initialized');
      })
      .catch((err: Error) => {
        hilog.error(DOMAIN, TAG, 'init failed: %{public}s', err.message);
      });
  }

  private static async store(): Promise<dataPreferences.Preferences> {
    if (ReaderPreferences.preferences) {
      return ReaderPreferences.preferences;
    }
    // 兜底：若 init 尚未完成，用一个空的临时对象会失败，需调用方保证 init 先行
    throw new Error('Preferences not initialized. Call ReaderPreferences.init first.');
  }

  // ---------- 书架 ----------
  static async getBooks(): Promise<Book[]> {
    try {
      const pref: dataPreferences.Preferences = await ReaderPreferences.store();
      const json: string = pref.getSync(KEY_BOOKS, '[]') as string;
      return JSON.parse(json) as Book[];
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'getBooks failed');
      return [];
    }
  }

  static async saveBooks(books: Book[]): Promise<void> {
    const pref: dataPreferences.Preferences = await ReaderPreferences.store();
    await pref.put(KEY_BOOKS, JSON.stringify(books));
    await pref.flush();
  }

  // ---------- 书签 ----------
  static async getBookmarks(): Promise<Bookmark[]> {
    try {
      const pref: dataPreferences.Preferences = await ReaderPreferences.store();
      const json: string = pref.getSync(KEY_BOOKMARKS, '[]') as string;
      return JSON.parse(json) as Bookmark[];
    } catch (err) {
      return [];
    }
  }

  static async saveBookmarks(bookmarks: Bookmark[]): Promise<void> {
    const pref: dataPreferences.Preferences = await ReaderPreferences.store();
    await pref.put(KEY_BOOKMARKS, JSON.stringify(bookmarks));
    await pref.flush();
  }

  // ---------- 排版设置 ----------
  static async getSettings(): Promise<ReaderSettings> {
    try {
      const pref: dataPreferences.Preferences = await ReaderPreferences.store();
      const json: string = pref.getSync(KEY_SETTINGS, '') as string;
      if (json.length > 0) {
        // 不能用 JSON.parse 直接断言：纯数据对象会丢失 backgroundColor()/textColor() 原型方法
        return ReaderSettings.fromJson(json);
      }
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'getSettings failed, use default');
    }
    return ReaderSettings.default();
  }

  static async saveSettings(settings: ReaderSettings): Promise<void> {
    const pref: dataPreferences.Preferences = await ReaderPreferences.store();
    await pref.put(KEY_SETTINGS, JSON.stringify(settings));
    await pref.flush();
  }

  // ---------- WebDAV 配置 ----------
  static async getWebDavConfig(): Promise<WebDavConfig> {
    try {
      const pref: dataPreferences.Preferences = await ReaderPreferences.store();
      const json: string = pref.getSync(KEY_WEBDAV, '') as string;
      if (json.length > 0) {
        // 同上：纯数据对象会丢失 isConfigured()/backupPath() 原型方法
        return WebDavConfig.fromJson(json);
      }
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'getWebDavConfig failed');
    }
    return new WebDavConfig();
  }

  static async saveWebDavConfig(config: WebDavConfig): Promise<void> {
    const pref: dataPreferences.Preferences = await ReaderPreferences.store();
    await pref.put(KEY_WEBDAV, JSON.stringify(config));
    await pref.flush();
  }
}
