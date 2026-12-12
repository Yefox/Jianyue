/**
 * 书签模型（笔记类功能只保留书签）
 */
export class Bookmark {
  /** 唯一标识 */
  id: string = '';
  /** 所属书籍 ID */
  bookId: string = '';
  /** 章节索引 */
  chapterIndex: number = 0;
  /** 章内字符偏移 */
  charOffset: number = 0;
  /** 书签所在页的简短摘要（用于列表展示，非批注） */
  excerpt: string = '';
  /** 创建时间戳（ms） */
  createdAt: number = 0;

  static create(bookId: string, chapterIndex: number, charOffset: number, excerpt: string): Bookmark {
    const bm = new Bookmark();
    bm.id = `${bookId}-${chapterIndex}-${charOffset}-${Date.now()}`;
    bm.bookId = bookId;
    bm.chapterIndex = chapterIndex;
    bm.charOffset = charOffset;
    bm.excerpt = excerpt.substring(0, 40);
    bm.createdAt = Date.now();
    return bm;
  }
}
