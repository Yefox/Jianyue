import fs from '@ohos.file.fs';
import common from '@ohos.app.ability.common';
import { Book, BookFormat, detectFormat } from '../model/Book';
import { Bookmark } from '../model/Bookmark';
import { ReaderSettings } from '../model/ReaderSettings';
import {
  WebDavConfig, BackupPayload, RemoteIndex, RemoteFileEntry,
  ProgressEntry, ProgressPayload, BookmarkEntry, BookmarkPayload, SyncResult
} from '../model/WebDavConfig';
import { ReaderPreferences } from './ReaderPreferences';
import { WebDavService } from './WebDavService';

const RAWFILE_PREFIX: string = 'rawfile:';

/** 备份/恢复编排服务 */
export class BackupService {
  /** 应用上下文，由 EntryAbility 注入，用于把下载的书写入应用沙箱 */
  static appContext: common.Context | null = null;

  // ==================== 旧整包备份（历史兼容） ====================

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

  static async restoreBackup(config: WebDavConfig, overwrite: boolean): Promise<boolean> {
    const payload: BackupPayload | null = await WebDavService.download(config);
    if (!payload || !overwrite) {
      return false;
    }
    try {
      const books: Book[] = JSON.parse(payload.books) as Book[];
      const bookmarks: Bookmark[] = JSON.parse(payload.bookmarks) as Bookmark[];
      const settings: ReaderSettings = ReaderSettings.fromJson(payload.settings);
      await ReaderPreferences.saveBooks(books);
      await ReaderPreferences.saveBookmarks(bookmarks);
      await ReaderPreferences.saveSettings(settings);
      return true;
    } catch (err) {
      return false;
    }
  }

  // ==================== 新分步备份 ====================

  /** 生成同步用的文件名：书名.扩展名（作为跨设备匹配键） */
  private static fileNameOf(book: Book): string {
    const ext: string = book.format === BookFormat.EPUB ? 'epub' : 'txt';
    return `${book.title}.${ext}`;
  }

  /** 读取本地书籍的原始字节；rawfile 示例书无沙箱字节，返回 null */
  private static readLocalFile(book: Book): ArrayBuffer | null {
    if (book.uri.startsWith(RAWFILE_PREFIX)) {
      return null;
    }
    try {
      const stat: fs.Stat = fs.statSync(book.uri);
      const file = fs.openSync(book.uri, fs.OpenMode.READ_ONLY);
      try {
        const buffer: ArrayBuffer = new ArrayBuffer(stat.size);
        fs.readSync(file.fd, buffer);
        return buffer;
      } finally {
        fs.closeSync(file);
      }
    } catch (err) {
      return null;
    }
  }

  /** 本地文件大小（字节），读取失败返回 -1 */
  private static localSize(book: Book): number {
    if (book.uri.startsWith(RAWFILE_PREFIX)) {
      return book.size;
    }
    try {
      return fs.statSync(book.uri).size;
    } catch (err) {
      return book.size;
    }
  }

  /** 完整上传书库 */
  static async uploadLibrary(config: WebDavConfig): Promise<SyncResult> {
    return await BackupService.uploadFiles(config, null);
  }

  /** 上传书架中选中的书（进度/书签/索引与远程合并，未选中书的数据保留） */
  static async uploadSelected(config: WebDavConfig, selectedIds: string[]): Promise<SyncResult> {
    return await BackupService.uploadFiles(config, selectedIds);
  }

  /**
   * 上传编排核心：selectedIds 为 null 时上传全部，否则只上传指定 book.id。
   * 1) 逐本上传小说文件（HEAD 比对文件名+大小，一致则跳过）
   * 2) 进度/书签/索引：选中模式先读远程已有数据再合并，避免丢失未选中书的数据
   */
  private static async uploadFiles(config: WebDavConfig, selectedIds: string[] | null): Promise<SyncResult> {
    const result: SyncResult = {
      uploadedFiles: 0, skippedFiles: 0, downloadedFiles: 0,
      progressUpdated: 0, bookmarkUpdated: 0, failed: 0
    };
    if (!config.isConfigured()) {
      result.failed++;
      return result;
    }

    const allBooks: Book[] = await ReaderPreferences.getBooks();
    const bookmarks: Bookmark[] = await ReaderPreferences.getBookmarks();
    // 本次要上传的书
    const books: Book[] = selectedIds === null
      ? allBooks
      : allBooks.filter((b: Book): boolean => selectedIds.indexOf(b.id) >= 0);
    if (books.length === 0) {
      return result;
    }

    const remoteIndex: RemoteIndex | null = await WebDavService.readIndex(config);
    const remoteSizeMap: Map<string, number> = new Map<string, number>();
    if (remoteIndex && remoteIndex.files) {
      for (const entry of remoteIndex.files) {
        remoteSizeMap.set(entry.name, entry.size);
      }
    }

    // 以文件名为 key 的合并容器；选中模式下用远程已有数据初始化，全量模式从空开始
    const indexByName: Map<string, number> = new Map<string, number>();
    const progressByName: Map<string, ProgressEntry> = new Map<string, ProgressEntry>();
    const bookmarksByName: Map<string, BookmarkEntry[]> = new Map<string, BookmarkEntry[]>();
    if (selectedIds !== null) {
      if (remoteIndex && remoteIndex.files) {
        for (const e of remoteIndex.files) {
          indexByName.set(e.name, e.size);
        }
      }
      const rp: ProgressPayload | null = await WebDavService.readProgress(config);
      if (rp && rp.items) {
        for (const p of rp.items) {
          progressByName.set(p.fileName, p);
        }
      }
      const rb: BookmarkPayload | null = await WebDavService.readBookmarks(config);
      if (rb && rb.items) {
        for (const item of rb.items) {
          const list: BookmarkEntry[] = bookmarksByName.get(item.fileName) ?? [];
          list.push(item);
          bookmarksByName.set(item.fileName, list);
        }
      }
    }

    // 选中书的 id→文件名，用于重建它的书签
    const selectedIdsSet: Set<string> = new Set<string>();
    for (const b of books) {
      selectedIdsSet.add(b.id);
    }

    for (const book of books) {
      const fileName: string = BackupService.fileNameOf(book);
      const localSize: number = BackupService.localSize(book);

      // 进度（按文件名覆盖到合并容器）
      progressByName.set(fileName, {
        fileName: fileName,
        progress: book.progress,
        lastChapter: book.lastChapter,
        lastOffset: book.lastOffset,
        lastReadAt: book.lastReadAt,
        pinned: book.pinned
      });
      // 该书的书签：用本地重建覆盖，未选中书保留远程原值
      const bmList: BookmarkEntry[] = [];
      for (const bm of bookmarks) {
        if (bm.bookId !== book.id) {
          continue;
        }
        bmList.push({
          id: bm.id,
          fileName: fileName,
          chapterIndex: bm.chapterIndex,
          charOffset: bm.charOffset,
          excerpt: bm.excerpt,
          createdAt: bm.createdAt
        });
      }
      bookmarksByName.set(fileName, bmList);

      // 内置示例书：无本地字节可传，跳过文件但保留进度记录
      if (book.uri.startsWith(RAWFILE_PREFIX)) {
        continue;
      }

      // 一致性判定：HEAD 大小优先，失败回退索引大小
      let remoteSize: number = -1;
      const headEntry: RemoteFileEntry | null = await WebDavService.headFile(config, fileName);
      if (headEntry && headEntry.size >= 0) {
        remoteSize = headEntry.size;
      } else if (remoteSizeMap.has(fileName)) {
        remoteSize = remoteSizeMap.get(fileName) as number;
      }
      if (remoteSize >= 0 && remoteSize === localSize) {
        result.skippedFiles++;
        indexByName.set(fileName, remoteSize);
        continue;
      }

      const bytes: ArrayBuffer | null = BackupService.readLocalFile(book);
      if (!bytes || bytes.byteLength === 0) {
        result.failed++;
        continue;
      }
      const ok: boolean = await WebDavService.uploadFile(config, fileName, bytes);
      if (ok) {
        result.uploadedFiles++;
        indexByName.set(fileName, bytes.byteLength);
      } else {
        result.failed++;
      }
    }

    // 合并容器 → payload
    const progressItems: ProgressEntry[] = [];
    for (const entry of progressByName) {
      progressItems.push(entry[1]);
    }
    const bookmarkItems: BookmarkEntry[] = [];
    for (const entry of bookmarksByName) {
      for (const item of entry[1]) {
        bookmarkItems.push(item);
      }
    }
    const indexEntries: RemoteFileEntry[] = [];
    for (const entry of indexByName) {
      indexEntries.push({ name: entry[0], size: entry[1] });
    }

    const progressPayload: ProgressPayload = { version: 1, items: progressItems };
    const bookmarkPayload: BookmarkPayload = { version: 1, items: bookmarkItems };
    const indexPayload: RemoteIndex = { version: 1, files: indexEntries };

    const okProgress: boolean = await WebDavService.uploadJson(
      config, WebDavConfig.progressFileName(), JSON.stringify(progressPayload));
    const okBookmarks: boolean = await WebDavService.uploadJson(
      config, WebDavConfig.bookmarksFileName(), JSON.stringify(bookmarkPayload));
    const okIndex: boolean = await WebDavService.uploadJson(
      config, WebDavConfig.indexFileName(), JSON.stringify(indexPayload));
    if (okProgress) { result.progressUpdated++; }
    if (okBookmarks) { result.bookmarkUpdated++; }
    if (!okIndex) { result.failed++; }

    return result;
  }

  /**
   * 下载书库：
   * 1) 发现远程文件：优先读 index.json，空则解析目录 HTML
   * 2) 逐本比对文件名+大小：一致则跳过文件传输，不一致则下载写入沙箱并登记书架
   * 3) 拉取 progress.json / bookmarks.json，按文件名回填本地进度与书签
   */
  static async downloadLibrary(config: WebDavConfig): Promise<SyncResult> {
    return await BackupService.downloadFiles(config, null);
  }

  /** 列出远程文件清单（供 UI 勾选下载） */
  static async listRemoteFiles(config: WebDavConfig): Promise<RemoteFileEntry[]> {
    return await WebDavService.listRemoteFiles(config);
  }

  /** 只下载用户勾选的文件；进度/书签同步范围也限定在这些文件 */
  static async downloadSelected(config: WebDavConfig, selectedNames: string[]): Promise<SyncResult> {
    return await BackupService.downloadFiles(config, selectedNames);
  }

  /** 下载编排核心：selectedNames 为 null 时下载全部，否则只下载指定文件 */
  private static async downloadFiles(config: WebDavConfig, selectedNames: string[] | null): Promise<SyncResult> {
    const result: SyncResult = {
      uploadedFiles: 0, skippedFiles: 0, downloadedFiles: 0,
      progressUpdated: 0, bookmarkUpdated: 0, failed: 0
    };
    if (!config.isConfigured()) {
      result.failed++;
      return result;
    }

    // 发现远程文件：索引为主，HTML 兜底补充
    const remoteIndex: RemoteIndex | null = await WebDavService.readIndex(config);
    const fileMap: Map<string, number> = new Map<string, number>();
    if (remoteIndex && remoteIndex.files) {
      for (const entry of remoteIndex.files) {
        fileMap.set(entry.name, entry.size);
      }
    }
    if (fileMap.size === 0) {
      const htmlEntries: RemoteFileEntry[] = await WebDavService.listDirectoryHtml(config);
      for (const entry of htmlEntries) {
        if (!fileMap.has(entry.name)) {
          fileMap.set(entry.name, entry.size);
        }
      }
    }
    if (fileMap.size === 0) {
      result.failed++;
      return result;
    }

    let books: Book[] = await ReaderPreferences.getBooks();
    const bookByName: Map<string, Book> = new Map<string, Book>();
    for (const book of books) {
      bookByName.set(BackupService.fileNameOf(book), book);
    }

    // 确保沙箱 books 目录存在
    const booksDir: string = BackupService.booksDirectory();
    if (booksDir.length > 0) {
      try {
        if (!fs.accessSync(booksDir)) {
          fs.mkdirSync(booksDir, true);
        }
      } catch (err) {
        // 目录创建失败时降级为写入 files 根目录
      }
    }

    for (const entry of fileMap.entries()) {
      const fileName: string = entry[0];
      // 勾选模式：跳过未选中的文件
      if (selectedNames !== null && selectedNames.indexOf(fileName) < 0) {
        continue;
      }
      let remoteSize: number = entry[1];
      const localBook: Book | undefined = bookByName.get(fileName);

      // HTML 扫描无大小时，HEAD 补一次
      if (remoteSize < 0) {
        const headEntry: RemoteFileEntry | null = await WebDavService.headFile(config, fileName);
        remoteSize = headEntry && headEntry.size >= 0 ? headEntry.size : -1;
      }

      // 一致性判定：本地已有同名书且大小一致 → 跳过文件，仅同步进度书签
      if (localBook !== undefined && remoteSize >= 0 && BackupService.localSize(localBook) === remoteSize) {
        result.skippedFiles++;
        continue;
      }

      const bytes: ArrayBuffer | null = await WebDavService.downloadFile(config, fileName);
      if (!bytes || bytes.byteLength === 0) {
        result.failed++;
        continue;
      }

      const savedPath: string = BackupService.saveToSandbox(fileName, bytes);
      if (savedPath.length === 0) {
        result.failed++;
        continue;
      }

      if (localBook !== undefined) {
        // 本地已有同名书：更新 uri/size，保留 id 让进度书签能接续
        localBook.uri = savedPath;
        localBook.size = bytes.byteLength;
        localBook.format = detectFormat(fileName);
      } else {
        const title: string = fileName.substring(0, fileName.length -
          (fileName.endsWith('.epub') ? 5 : 4));
        const book: Book = Book.fromUri(savedPath, title, detectFormat(fileName), bytes.byteLength);
        books.push(book);
        bookByName.set(fileName, book);
      }
      result.downloadedFiles++;
    }

    // 本次同步涉及的书名集合：全量下载时为所有本地书，勾选模式时仅选中的书
    const targetNames: Set<string> = new Set<string>();
    if (selectedNames === null) {
      for (const name of bookByName.keys()) {
        targetNames.add(name);
      }
    } else {
      for (const name of selectedNames) {
        targetNames.add(name);
      }
    }

    // 回填进度（按文件名）
    const progressPayload: ProgressPayload | null = await WebDavService.readProgress(config);
    if (progressPayload && progressPayload.items) {
      for (const p of progressPayload.items) {
        if (!targetNames.has(p.fileName)) {
          continue;
        }
        const book: Book | undefined = bookByName.get(p.fileName);
        if (book === undefined) {
          continue;
        }
        book.progress = p.progress;
        book.lastChapter = p.lastChapter;
        book.lastOffset = p.lastOffset;
        book.lastReadAt = p.lastReadAt;
        book.pinned = p.pinned;
        result.progressUpdated++;
      }
    }

    // 回填书签（按文件名 → 本地 bookId）
    const bookmarkPayload: BookmarkPayload | null = await WebDavService.readBookmarks(config);
    if (bookmarkPayload && bookmarkPayload.items) {
      const newBookmarks: Bookmark[] = await ReaderPreferences.getBookmarks();
      // 仅移除"本次涉及书目"的旧书签再按远程重建，未选中书的书签保持不动
      const syncedIds: Set<string> = new Set<string>();
      for (const name of targetNames) {
        const b: Book | undefined = bookByName.get(name);
        if (b !== undefined) {
          syncedIds.add(b.id);
        }
      }
      const kept: Bookmark[] = newBookmarks.filter((bm: Bookmark): boolean => !syncedIds.has(bm.bookId));
      for (const item of bookmarkPayload.items) {
        if (!targetNames.has(item.fileName)) {
          continue;
        }
        const book: Book | undefined = bookByName.get(item.fileName);
        if (book === undefined) {
          continue;
        }
        const bm: Bookmark = new Bookmark();
        bm.id = item.id;
        bm.bookId = book.id;
        bm.chapterIndex = item.chapterIndex;
        bm.charOffset = item.charOffset;
        bm.excerpt = item.excerpt;
        bm.createdAt = item.createdAt;
        kept.push(bm);
        result.bookmarkUpdated++;
      }
      await ReaderPreferences.saveBookmarks(kept);
    }

    await ReaderPreferences.saveBooks(books);
    return result;
  }

  /** 下载文件保存目录：应用沙箱 files/books */
  private static booksDirectory(): string {
    if (!BackupService.appContext) {
      return '';
    }
    return `${BackupService.appContext.filesDir}/books`;
  }

  /** 把远程文件字节写入沙箱，返回可直接被 fs/BookParser 使用的路径；失败返回空串 */
  private static saveToSandbox(fileName: string, bytes: ArrayBuffer): string {
    if (!BackupService.appContext) {
      return '';
    }
    const dir: string = BackupService.booksDirectory();
    try {
      if (!fs.accessSync(dir)) {
        fs.mkdirSync(dir, true);
      }
      const path: string = `${dir}/${fileName}`;
      const file = fs.openSync(path,
        fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      try {
        fs.writeSync(file.fd, bytes);
      } finally {
        fs.closeSync(file);
      }
      return path;
    } catch (err) {
      return '';
    }
  }
}
