/**
 * 书籍元数据模型
 * 仅支持 EPUB / TXT（PDF 已明确不支持）
 */
export enum BookFormat {
  EPUB = 'epub',
  TXT = 'txt',
  UNKNOWN = 'unknown'
}

export class Book {
  /** 唯一标识（文档 URI 的哈希） */
  id: string = '';
  /** 显示书名（文件名或 EPUB metadata 标题） */
  title: string = '';
  /** 用户选择的文件 URI（file picker 返回） */
  uri: string = '';
  /** 文件格式 */
  format: BookFormat = BookFormat.UNKNOWN;
  /** 文件大小（字节） */
  size: number = 0;
  /** 导入时间戳（ms） */
  addedAt: number = 0;
  /** 上次阅读时间戳（ms） */
  lastReadAt: number = 0;
  /** 阅读进度 0~1 */
  progress: number = 0;
  /** 上次读到的章节索引 */
  lastChapter: number = 0;
  /** 上次读到的字符偏移（章内） */
  lastOffset: number = 0;
  /** 是否已置顶 */
  pinned: boolean = false;

  static fromUri(uri: string, title: string, format: BookFormat, size: number): Book {
    const book = new Book();
    book.id = hashString(uri);
    book.uri = uri;
    book.title = title;
    book.format = format;
    book.size = size;
    book.addedAt = Date.now();
    book.lastReadAt = 0;
    return book;
  }
}

/** 简单的字符串哈希（用于生成书籍 ID） */
export function hashString(input: string): string {
  let hash: number = 5381;
  for (let i = 0; i < input.length; i++) {
    hash = ((hash << 5) + hash) ^ input.charCodeAt(i);
  }
  return (hash >>> 0).toString(16).padStart(8, '0');
}

/** 从文件名推断格式 */
export function detectFormat(fileName: string): BookFormat {
  const lower: string = fileName.toLowerCase();
  if (lower.endsWith('.epub')) {
    return BookFormat.EPUB;
  }
  if (lower.endsWith('.txt')) {
    return BookFormat.TXT;
  }
  return BookFormat.UNKNOWN;
}
