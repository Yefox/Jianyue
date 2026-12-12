import { describe, beforeAll, beforeEach, afterEach, afterAll, it, expect } from '@ohos/hypium';
import { LayoutEngine, Viewport } from '../../../main/ets/service/LayoutEngine';
import { ReaderSettings } from '../../../main/ets/model/ReaderSettings';
import { TxtParser } from '../../../main/ets/service/TxtParser';

export default function layoutEngineTest(): void {
  describe('LayoutEngine', () => {
    const viewport: Viewport = { width: 360, height: 640 };

    it('paginate_produces_pages', 0, (): void => {
      const settings = new ReaderSettings();
      const text: string = '第一章\n' + '这是一段用于测试分页的正文内容。'.repeat(50);
      const pages = LayoutEngine.paginate(text, settings, viewport);
      expect(pages.length > 1).assertTrue();
    });

    it('page_offsets_are_sequential', 0, (): void => {
      const settings = new ReaderSettings();
      const text: string = '测试内容'.repeat(200);
      const pages = LayoutEngine.paginate(text, settings, viewport);
      for (let i = 1; i < pages.length; i++) {
        expect(pages[i].startOffset >= pages[i - 1].startOffset).assertTrue();
      }
    });

    it('empty_text_produces_one_page', 0, (): void => {
      const pages = LayoutEngine.paginate('', new ReaderSettings(), viewport);
      expect(pages.length).assertEqual(1);
    });

    it('progress_is_bounded', 0, (): void => {
      expect(LayoutEngine.progressOf(0, 10, 0, 100) >= 0).assertTrue();
      expect(LayoutEngine.progressOf(9, 10, 100, 100) <= 1).assertTrue();
    });
  });

  describe('TxtParser', () => {
    it('splits_chinese_chapters', 0, (): void => {
      const content: string = '第一章 开始\n正文A\n\n第二章 继续\n正文B';
      const book = TxtParser.splitChapters(content, '测试书');
      expect(book.chapters.length >= 2).assertTrue();
    });

    it('single_chapter_when_no_marker', 0, (): void => {
      const book = TxtParser.splitChapters('一段没有章节标记的文本', '测试书');
      expect(book.chapters.length).assertEqual(1);
    });
  });
}
