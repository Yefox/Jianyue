import { Book } from '../model/Book';
import { Bookmark } from '../model/Bookmark';
import { ReaderSettings } from '../model/ReaderSettings';
import { WebDavConfig, BackupPayload } from '../model/WebDavConfig';
import { ReaderPreferences } from './ReaderPreferences';
import { WebDavService } from './WebDavService';

/** 备份/恢复编排服务 */
export class BackupService {

  /** 上传备份：把本地数据打包传到 WebDAV */
  static async uploadBackup(config: WebDavConfig): Promise<boolean> {
    const books: Book[] = await ReaderPreferences.getBooks();
    const bookmarks: Bookmark[] = await ReaderPreferences.getBookmarks();
    const settings: ReaderSettings = await ReaderPreferences.getSettings();

    const payload: BackupPayload = {
      version: 1,
      exportedAt: Date.now(),
      books: JSON.stringify(books),
      bookmarks: JSON.stringify(bookmarks),
      settings: JSON.stringify(settings)
    };
    return await WebDavService.upload(config, payload);
  }

  /**
   * 下载恢复：从 WebDAV 拉取并覆盖本地
   * @param overwrite 是否覆盖现有数据（页面需二次确认）
   */
  static async restoreBackup(config: WebDavConfig, overwrite: boolean): Promise<boolean> {
    const payload: BackupPayload | null = await WebDavService.download(config);
    if (!payload) {
      return false;
    }
    if (!overwrite) {
      // 合并模式：当前骨架先实现"仅覆盖"，P1 可细化合并策略
      return false;
    }
    try {
      const books: Book[] = JSON.parse(payload.books) as Book[];
      const bookmarks: Bookmark[] = JSON.parse(payload.bookmarks) as Bookmark[];
      const settings: ReaderSettings = JSON.parse(payload.settings) as ReaderSettings;
      await ReaderPreferences.saveBooks(books);
      await ReaderPreferences.saveBookmarks(bookmarks);
      await ReaderPreferences.saveSettings(settings);
      return true;
    } catch (err) {
      return false;
    }
  }
}
