import fs from '@ohos.file.fs';
import util from '@ohos.util';
import { Chapter, ParsedBook } from '../model/ReadingContent';

const UTF8: string = 'utf-8';

/**
 * TXT 解析器
 * - 读取文件为 ArrayBuffer
 * - UTF-8 解码（GBK/GB18030 等在 P1 通过 iconv-lite 移植支持）
 * - 按空行/章节标题正则切章
 */
export class TxtParser {

  /**
   * 解析 TXT 文件
   * @param uri 用户选择的文件 URI
   * @param title 书名（文件名）
   */
  static async parse(uri: string, title: string): Promise<ParsedBook> {
    const content: string = await TxtParser.readText(uri);
    return TxtParser.splitChapters(content, title);
  }

  /** 读取并解码文件文本 */
  static async readText(uri: string): Promise<string> {
    let file = fs.openSync(uri, fs.OpenMode.READ_ONLY);
    try {
      const stat: fs.Stat = fs.statSync(uri);
      const buffer: ArrayBuffer = new ArrayBuffer(stat.size);
      fs.readSync(file.fd, buffer);
      const decoder = new util.TextDecoder(UTF8);
      return decoder.decode(new Uint8Array(buffer));
    } finally {
      fs.closeSync(file);
    }
  }

  /**
   * 按中文章节标题切章，如「第一章」「第1章」「Chapter 1」
   * 若没检测到章节，则作为单章处理
   */
  static splitChapters(content: string, title: string): ParsedBook {
    const result = new ParsedBook();
    result.title = title;
    result.author = '';

    // 中文/英文章节标题正则，保留分隔符
    const chapterRegex: RegExp = /(?=第[一二三四五六七八九十百千万\d零〇]+[章节回部卷篇]|CHAPTER\s+\d+|Chapter\s+\d+)/g;
    const parts: string[] = content.split(chapterRegex);

    if (parts.length <= 1) {
      // 未识别章节：按空行分段，作为单章
      result.chapters.push(new Chapter(0, '正文', content.trim()));
      return result;
    }

    let index: number = 0;
    for (const part of parts) {
      const trimmed: string = part.trim();
      if (trimmed.length === 0) {
        continue;
      }
      // 取第一行作为章节标题
      const firstLineEnd: number = trimmed.indexOf('\n');
      const chapterTitle: string = firstLineEnd > 0
        ? trimmed.substring(0, firstLineEnd).trim()
        : `第 ${index + 1} 章`;
      result.chapters.push(new Chapter(index, chapterTitle, trimmed));
      index++;
    }

    return result;
  }
}
