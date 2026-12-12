import { Chapter, ParsedBook } from '../model/ReadingContent';
import { TxtParser } from './TxtParser';
import fs from '@ohos.file.fs';
import { zlib } from '@kit.BasicServicesKit';
import hilog from '@ohos.hilog';

const DOMAIN: number = 0x5A17;
const TAG: string = 'EpubParser';

/**
 * EPUB 解析器
 *
 * EPUB 本质是 ZIP 包，结构：
 *   mimetype
 *   META-INF/container.xml  -> 指向 OPF 路径
 *   OEBPS/content.opf        -> manifest(spine) 列出章节文件顺序
 *   各 .xhtml/.html 章节文件
 *
 * 解析流程：把用户选中的 .epub 复制到应用沙箱缓存目录并改后缀为 .zip，
 * 用系统 zlib.decompressFile 解压，再从解压目录读 container.xml / OPF / 章节。
 * 系统解压 API 要求 inFile/outFile 均为沙箱路径、inFile 后缀为 .zip、outFile 目录须预先存在。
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
   * 解析 EPUB 文件：解压到沙箱缓存目录后读取章节
   * @param uri 用户选中的 EPUB 文件 URI（或 rawfile: 前缀）
   * @param fallbackTitle 文件名兜底书名
   */
  static async parse(uri: string, fallbackTitle: string): Promise<ParsedBook> {
    const result = new ParsedBook();
    result.title = fallbackTitle;

    let extractDir: string = '';
    try {
      extractDir = await EpubParser.unpack(uri);
      if (extractDir.length === 0) {
        throw new Error('unpack failed');
      }

      const containerPath: string = `${extractDir}/META-INF/container.xml`;
      const containerXml: string = await TxtParser.readText(containerPath);
      const opfPath: string = decodeURIComponent(extractOpfPath(containerXml));
      const opfXml: string = await TxtParser.readText(`${extractDir}/${opfPath}`);
      const opf: OpfInfo = parseOpf(opfXml);

      if (opf.title.length > 0) {
        result.title = opf.title;
      }
      result.author = opf.author;

      // OPF 所在目录作为章节根
      const opfDir: string = opfPath.substring(0, opfPath.lastIndexOf('/'));
      let index: number = 0;
      for (const rawHref of opf.chapterHrefs) {
        // href 可能带 URL 编码（%20 等）或 #锚点，先清洗
        const href: string = EpubParser.cleanHref(rawHref);
        if (href.length === 0 || href.startsWith('http')) {
          continue;
        }
        const fullPath: string = opfDir.length > 0
          ? `${extractDir}/${opfDir}/${href}`
          : `${extractDir}/${href}`;
        try {
          const xhtml: string = await TxtParser.readText(fullPath);
          const parsed = xhtmlToText(xhtml);
          if (parsed.text.length === 0) {
            continue;
          }
          const title: string = parsed.title.length > 0 ? parsed.title : `第 ${index + 1} 节`;
          result.chapters.push(new Chapter(index, title, parsed.text));
          index++;
        } catch (err) {
          // 单个章节读取失败则跳过，不影响整书
        }
      }
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'parse failed: %{public}s', JSON.stringify(err));
      result.chapters.push(new Chapter(0, '正文', '（EPUB 解析失败：文件损坏或格式不支持）'));
    }

    return result;
  }

  /**
   * 把 EPUB 解压到沙箱缓存目录，返回解压根目录。
   * 同一文件用 uri 的简单哈希做目录名，重复打开可复用已有解压结果。
   */
  private static async unpack(uri: string): Promise<string> {
    if (!TxtParser.appContext) {
      hilog.error(DOMAIN, TAG, 'unpack failed: no app context');
      return '';
    }
    const cacheRoot: string = TxtParser.appContext.cacheDir;
    const key: string = EpubParser.hashUri(uri);
    const outDir: string = `${cacheRoot}/epub_${key}`;
    const zipPath: string = `${cacheRoot}/epub_${key}.zip`;

    try {
      // 已解压过则直接复用（同一本书 uri 不变、内容不变）
      if (fs.accessSync(outDir)) {
        return outDir;
      }
      // 1) 复制 epub 到沙箱并改成 .zip 后缀（decompressFile 要求 .zip + 沙箱路径）
      await fs.copyFile(uri, zipPath);
      // 2) 建解压目标目录（必须先存在）
      fs.mkdirSync(outDir, true);
      // 3) 系统解压
      await zlib.decompressFile(zipPath, outDir);
      // 4) 删除临时 zip，只留解压目录供复用
      try {
        fs.unlinkSync(zipPath);
      } catch (err) {
        // 临时文件清理失败不影响解析
      }
      return outDir;
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'unpack exception: %{public}s', JSON.stringify(err));
      // 清理可能残留的半成品，下次重试
      try {
        fs.unlinkSync(zipPath);
      } catch (e) {
        // ignore
      }
      return '';
    }
  }

  /** uri -> 简单稳定哈希（djb2），用作解压目录名，避免中文/特殊字符路径 */
  private static hashUri(uri: string): string {
    let hash: number = 5381;
    for (let i: number = 0; i < uri.length; i++) {
      hash = ((hash << 5) + hash + uri.charCodeAt(i)) & 0x7fffffff;
    }
    return hash.toString(36);
  }

  /** 清洗章节 href：去 #锚点、解 URL 编码、去前导斜杠 */
  private static cleanHref(href: string): string {
    let h: string = href.split('#')[0].trim();
    try {
      h = decodeURIComponent(h);
    } catch (err) {
      // 非法编码保持原样
    }
    while (h.startsWith('/')) {
      h = h.substring(1);
    }
    return h;
  }

  /** 暴露工具方法供测试使用 */
  static extractOpfPathForTest = extractOpfPath;
  static parseOpfForTest = parseOpf;
  static xhtmlToTextForTest = xhtmlToText;
}
