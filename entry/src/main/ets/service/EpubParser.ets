import { Chapter, ParsedBook } from '../model/ReadingContent';
import { TxtParser } from './TxtParser';

/**
 * EPUB 解析器（P0 骨架）
 *
 * EPUB 本质是 ZIP 包，结构：
 *   mimetype
 *   META-INF/container.xml  -> 指向 OPF 路径
 *   OEBPS/content.opf        -> manifest(spine) 列出章节文件顺序
 *   各 .xhtml/.html 章节文件
 *
 * 说明：HarmonyOS 标准库对 ZIP 单条目解压支持有限，
 * 本骨架展示完整解析流程与数据模型，实际 ZIP 目录遍历在 P1
 * 通过移植轻量 zip 库（如 jszip 的 ArkTS 适配）补全。
 * 当前实现：能解析"已解压到目录"的 EPUB（调试用），并保留接口。
 */

/** 从 container.xml 找 OPF 路径 */
function extractOpfPath(containerXml: string): string {
  const match: RegExpMatchArray | null = containerXml.match(/full-path=["']([^"']+\.opf)["']/i);
  return match ? match[1] : 'OEBPS/content.opf';
}

/** 解析 OPF 里的 spine -> idref 顺序，以及 manifest 的 href 映射 */
interface OpfInfo {
  chapterHrefs: string[];
  title: string;
  author: string;
}

function parseOpf(opfXml: string): OpfInfo {
  const info: OpfInfo = { chapterHrefs: [], title: '', author: '' };

  // title / author
  const titleMatch: RegExpMatchArray | null = opfXml.match(/<dc:title[^>]*>([^<]*)<\/dc:title>/i);
  const authorMatch: RegExpMatchArray | null = opfXml.match(/<dc:creator[^>]*>([^<]*)<\/dc:creator>/i);
  if (titleMatch) {
    info.title = titleMatch[1].trim();
  }
  if (authorMatch) {
    info.author = authorMatch[1].trim();
  }

  // manifest: <item id="c1" href="Text/ch1.xhtml" .../>
  const idToHref: Map<string, string> = new Map();
  const itemRegex: RegExp = /<item\b[^>]*\bid=["']([^"']+)["'][^>]*\bhref=["']([^"']+)["'][^>]*\/?>/gi;
  let itemMatch: RegExpExecArray | null;
  while ((itemMatch = itemRegex.exec(opfXml)) !== null) {
    idToHref.set(itemMatch[1], itemMatch[2]);
  }

  // spine: <itemref idref="c1"/>
  const spineRegex: RegExp = /<itemref\b[^>]*\bidref=["']([^"']+)["'][^>]*\/?>/gi;
  let spineMatch: RegExpExecArray | null;
  while ((spineMatch = spineRegex.exec(opfXml)) !== null) {
    const href: string | undefined = idToHref.get(spineMatch[1]);
    if (href) {
      info.chapterHrefs.push(href);
    }
  }
  return info;
}

/** 去除 XHTML 标签，提取纯文本与标题 */
interface XhtmlResult {
  title: string;
  text: string;
}

function xhtmlToText(xhtml: string): XhtmlResult {
  // 移除 script/style
  let cleaned: string = xhtml.replace(/<(script|style)[\s\S]*?<\/\1>/gi, '');
  // 提取 <h1..h3> 标题
  let title: string = '';
  const headingMatch: RegExpMatchArray | null = cleaned.match(/<h[1-3][^>]*>([\s\S]*?)<\/h[1-3]>/i);
  if (headingMatch) {
    title = headingMatch[1].replace(/<[^>]+>/g, '').trim();
  }
  // 去所有标签
  cleaned = cleaned.replace(/<[^>]+>/g, ' ');
  // 解码常见 HTML 实体
  cleaned = cleaned
    .replace(/&nbsp;/g, ' ')
    .replace(/&amp;/g, '&')
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&quot;/g, '"')
    .replace(/&#(\d+);/g, (_all: string, code: string): string => String.fromCharCode(parseInt(code, 10)));
  // 归一化空白
  cleaned = cleaned.replace(/[ \t]+/g, ' ').replace(/\n{3,}/g, '\n\n').trim();
  const result: XhtmlResult = { title: title, text: cleaned };
  return result;
}

export class EpubParser {

  /**
   * 解析 EPUB 文件
   * 当前骨架：从同名的解压目录读取章节（P1 接入完整 ZIP 解析）
   * @param uri EPUB 文件 URI
   * @param fallbackTitle 文件名兜底书名
   */
  static async parse(uri: string, fallbackTitle: string): Promise<ParsedBook> {
    const result = new ParsedBook();
    result.title = fallbackTitle;

    try {
      // 定位解压目录：与 epub 同级的同名文件夹
      const parentDir: string = uri.substring(0, uri.lastIndexOf('/'));
      const fileName: string = uri.substring(uri.lastIndexOf('/') + 1).replace(/\.epub$/i, '');
      const extractDir: string = `${parentDir}/${fileName}`;

      const containerPath: string = `${extractDir}/META-INF/container.xml`;
      const containerXml: string = await TxtParser.readText(containerPath);
      const opfPath: string = extractOpfPath(containerXml);
      const opfXml: string = await TxtParser.readText(`${extractDir}/${opfPath}`);
      const opf: OpfInfo = parseOpf(opfXml);

      if (opf.title.length > 0) {
        result.title = opf.title;
      }
      result.author = opf.author;

      // OPF 所在目录作为章节根
      const opfDir: string = opfPath.substring(0, opfPath.lastIndexOf('/'));
      let index: number = 0;
      for (const href of opf.chapterHrefs) {
        const fullPath: string = opfDir.length > 0
          ? `${extractDir}/${opfDir}/${href}`
          : `${extractDir}/${href}`;
        try {
          const xhtml: string = await TxtParser.readText(fullPath);
          const parsed = xhtmlToText(xhtml);
          const title: string = parsed.title.length > 0 ? parsed.title : `第 ${index + 1} 节`;
          result.chapters.push(new Chapter(index, title, parsed.text));
          index++;
        } catch (err) {
          // 单个章节读取失败则跳过，不影响整书
        }
      }
    } catch (err) {
      // 解析失败：返回仅含书名的空书，调用方提示用户
      result.chapters.push(new Chapter(0, '正文', '（EPUB 解析失败，请在 P1 接入完整 ZIP 解析）'));
    }

    return result;
  }

  /** 暴露工具方法供测试使用 */
  static extractOpfPathForTest = extractOpfPath;
  static parseOpfForTest = parseOpf;
  static xhtmlToTextForTest = xhtmlToText;
}
