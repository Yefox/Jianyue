/**
 * 解析后的阅读内容模型
 * 排版引擎的输入：章节列表；不依赖 PDF
 */

/** 目录项 */
export class Chapter {
  /** 章节索引 */
  index: number = 0;
  /** 章节标题 */
  title: string = '';
  /** 章节正文（纯文本，已去除 HTML 标签） */
  text: string = '';

  constructor(index: number, title: string, text: string) {
    this.index = index;
    this.title = title;
    this.text = text;
  }
}

/** 解析结果 */
export class ParsedBook {
  /** 书名（来自 EPUB metadata 或文件名） */
  title: string = '';
  /** 作者（如有） */
  author: string = '';
  /** 章节列表 */
  chapters: Chapter[] = [];

  /** 总字数（估算） */
  totalChars(): number {
    let total: number = 0;
    for (const chapter of this.chapters) {
      total += chapter.text.length;
    }
    return total;
  }
}

/** 一页排版结果 */
export class LayoutPage {
  /** 页内文本（含换行） */
  content: string = '';
  /** 起始字符偏移（章内） */
  startOffset: number = 0;
  /** 结束字符偏移（章内） */
  endOffset: number = 0;

  constructor(content: string, startOffset: number, endOffset: number) {
    this.content = content;
    this.startOffset = startOffset;
    this.endOffset = endOffset;
  }
}
