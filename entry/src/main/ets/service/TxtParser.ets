import fs from '@ohos.file.fs';
import util from '@ohos.util';
import { common } from '@kit.AbilityKit';
import { Chapter, ParsedBook } from '../model/ReadingContent';

const UTF8: string = 'utf-8';
const GBK: string = 'gbk';
/** rawfile URI 前缀：内置示例书等打包资源走 resourceManager 读取 */
const RAWFILE_PREFIX: string = 'rawfile:';

/**
 * TXT 解析器
 * - 读取字节流（支持用户文件 / rawfile 内置资源）
 * - 编码自动检测：UTF-8 BOM → 严格 UTF-8 → GBK 回退（覆盖 GB2312/GB18030）
 * - 按中文章节标题正则切章
 */
export class TxtParser {
  /** 应用上下文，由 EntryAbility 注入，用于读取 rawfile */
  static appContext: common.Context | null = null;

  /**
   * 解析 TXT 文件
   * @param uri 用户选择的文件 URI，或 rawfile:xxx 内置资源
   * @param title 书名（文件名）
   */
  static async parse(uri: string, title: string): Promise<ParsedBook> {
    const content: string = await TxtParser.readText(uri);
    return TxtParser.splitChapters(content, title);
  }

  /** 读取并解码文件文本 */
  static async readText(uri: string): Promise<string> {
    let bytes: Uint8Array;
    if (uri.startsWith(RAWFILE_PREFIX)) {
      // 内置 rawfile 资源
      const relativePath: string = uri.substring(RAWFILE_PREFIX.length);
      if (!TxtParser.appContext) {
        return '';
      }
      try {
        bytes = TxtParser.appContext.resourceManager.getRawFileContentSync(relativePath);
      } catch (err) {
        return '';
      }
    } else {
      // 用户选择的文件
      const file = fs.openSync(uri, fs.OpenMode.READ_ONLY);
      try {
        const stat: fs.Stat = fs.statSync(uri);
        const buffer: ArrayBuffer = new ArrayBuffer(stat.size);
        fs.readSync(file.fd, buffer);
        bytes = new Uint8Array(buffer);
      } finally {
        fs.closeSync(file);
      }
    }
    return TxtParser.decodeBytes(bytes);
  }

  /** 编码自动检测：UTF-8 BOM → 严格 UTF-8 → GBK 回退 */
  private static decodeBytes(bytes: Uint8Array): string {
    // 1) UTF-8 BOM
    if (bytes.length >= 3 && bytes[0] === 0xEF && bytes[1] === 0xBB && bytes[2] === 0xBF) {
      const decoder = new util.TextDecoder(UTF8);
      return decoder.decodeToString(bytes.subarray(3));
    }
    // 2) 严格 UTF-8 校验（fatal=true，非法字节序列会抛错）
    try {
      const strict = new util.TextDecoder(UTF8, { fatal: true });
      return strict.decodeToString(bytes);
    } catch (err) {
      // 3) 回退 GBK（兼容 GB2312 / GB18030 常用汉字）
      const fallback = new util.TextDecoder(GBK);
      return fallback.decodeToString(bytes);
    }
  }

  /**
   * 按中文章节标题切章，如「第一章」「第1章」「楔子」「Chapter 1」
   * 若没检测到章节，则作为单章处理
   */
  static splitChapters(content: string, title: string): ParsedBook {
    const result = new ParsedBook();
    result.title = title;
    result.author = '';

    // 中文/英文章节标题正则，保留分隔符
    const chapterRegex: RegExp = /(?=第[一二三四五六七八九十百千万\d零〇]+[章节回部卷篇]|楔子|序章|CHAPTER\s+\d+|Chapter\s+\d+)/g;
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
      // 取第一行作为章节标题；若首行较短（<=40字）视为标题行，从正文中剔除避免重复显示
      const firstLineEnd: number = trimmed.indexOf('\n');
      let chapterTitle: string;
      let chapterText: string;
      if (firstLineEnd > 0) {
        const firstLine: string = trimmed.substring(0, firstLineEnd).trim();
        if (firstLine.length <= 40) {
          chapterTitle = firstLine;
          chapterText = trimmed.substring(firstLineEnd + 1).trim();
        } else {
          chapterTitle = `第 ${index + 1} 章`;
          chapterText = trimmed;
        }
      } else {
        chapterTitle = `第 ${index + 1} 章`;
        chapterText = trimmed;
      }
      result.chapters.push(new Chapter(index, chapterTitle, chapterText));
      index++;
    }

    return result;
  }
}
