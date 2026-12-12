import { LayoutPage } from '../model/ReadingContent';
import { ReaderSettings } from '../model/ReaderSettings';

/**
 * 轻量排版引擎（P0 自研 ArkTS）
 * 输入：章节纯文本 + 排版设置 + 视口尺寸
 * 输出：分页后的页面数组（每页带字符偏移，用于进度与书签定位）
 *
 * 按字符宽度估算折行（中文按 1 字宽、英文/数字按 0.55 字宽），
 * 满足"够用"的分页；P1 可替换为更精确的字形测量。
 */

export interface Viewport {
  width: number;   // px
  height: number;  // px
}

export class LayoutEngine {

  /** 把一章文本排成多页 */
  static paginate(text: string, settings: ReaderSettings, viewport: Viewport): LayoutPage[] {
    const pages: LayoutPage[] = [];
    const lines: string[] = LayoutEngine.wrapLines(text, settings, viewport.width);

    // 每页可容纳行数
    const lineHeightPx: number = settings.fontSize * settings.lineHeight;
    const usableHeight: number = viewport.height - 2 * settings.marginVertical;
    const linesPerPage: number = Math.max(1, Math.floor(usableHeight / lineHeightPx));

    let charCursor: number = 0; // 章内字符偏移
    for (let start: number = 0; start < lines.length; start += linesPerPage) {
      const end: number = Math.min(start + linesPerPage, lines.length);
      let pageContent: string = '';
      for (let i: number = start; i < end; i++) {
        pageContent += lines[i];
        if (i < end - 1) {
          pageContent += '\n';
        }
      }
      const pageStartOffset: number = charCursor;
      charCursor += pageContent.replace(/\n/g, '').length;
      pages.push(new LayoutPage(pageContent, pageStartOffset, charCursor));
    }

    // 空文本也保留一页，避免阅读页空白无内容
    if (pages.length === 0) {
      pages.push(new LayoutPage('', 0, 0));
    }
    return pages;
  }

  /** 按可用宽度折行（含首行缩进、段间距语义由 \n 保留） */
  private static wrapLines(text: string, settings: ReaderSettings, viewportWidth: number): string[] {
    const usableWidth: number = viewportWidth - 2 * settings.marginHorizontal;
    const charWidth: number = settings.fontSize + settings.letterSpacing;
    const maxChars: number = Math.max(8, Math.floor(usableWidth / charWidth));
    const indentSpaces: string = '　　'; // 两个全角空格 = 首行缩进

    const result: string[] = [];
    const paragraphs: string[] = text.split(/\n+/);

    for (let p: number = 0; p < paragraphs.length; p++) {
      let para: string = paragraphs[p].trim();
      if (para.length === 0) {
        continue;
      }
      if (settings.firstLineIndent > 0) {
        para = indentSpaces + para;
      }

      // 按"字宽"折行
      let current: string = '';
      let widthUsed: number = 0;
      for (let i: number = 0; i < para.length; i++) {
        const ch: string = para.charAt(i);
        const w: number = LayoutEngine.isWide(ch) ? 1 : 0.55;
        if (widthUsed + w > maxChars && current.length > 0) {
          result.push(current);
          current = '';
          widthUsed = 0;
        }
        current += ch;
        widthUsed += w;
      }
      if (current.length > 0) {
        result.push(current);
      }
      // 段间距：插入空行近似
      if (settings.paragraphGap > 0 && p < paragraphs.length - 1) {
        result.push('');
      }
    }
    return result;
  }

  /** 是否全角字符（中日韩） */
  private static isWide(ch: string): boolean {
    const code: number = ch.charCodeAt(0);
    return code >= 0x2E80 && code <= 0x9FFF;
  }

  /** 计算整本书的阅读进度（0~1） */
  static progressOf(chapterIndex: number, chapterCount: number, offsetInChapter: number, chapterChars: number): number {
    if (chapterCount <= 0) {
      return 0;
    }
    const before: number = chapterIndex / chapterCount;
    const within: number = chapterChars > 0 ? (offsetInChapter / chapterChars) / chapterCount : 0;
    return Math.min(1, Math.max(0, before + within));
  }
}
