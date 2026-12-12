import { Book, BookFormat } from '../model/Book';
import { ParsedBook } from '../model/ReadingContent';
import { TxtParser } from './TxtParser';
import { EpubParser } from './EpubParser';

/** 统一解析入口：按格式分派 */
export class BookParser {
  static async parse(book: Book): Promise<ParsedBook> {
    switch (book.format) {
      case BookFormat.TXT:
        return await TxtParser.parse(book.uri, book.title);
      case BookFormat.EPUB:
        return await EpubParser.parse(book.uri, book.title);
      case BookFormat.UNKNOWN:
      default:
        const result = new ParsedBook();
        result.title = book.title;
        return result;
    }
  }

  static isSupported(format: BookFormat): boolean {
    return format === BookFormat.TXT || format === BookFormat.EPUB;
  }
}
