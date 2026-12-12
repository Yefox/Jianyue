import router from '@ohos.router';
import promptAction from '@ohos.promptAction';
import { Book, BookFormat, detectFormat } from '../model/Book';
import { ReaderPreferences } from '../service/ReaderPreferences';
import { UiStyle } from '../common/UiStyle';
import picker from '@ohos.file.picker';
import fs from '@ohos.file.fs';

/**
 * 导入中心
 * - 本地文件导入（系统选择器）
 * - WebDAV 下载恢复 -> 跳转 WebDavPage
 */
@Entry
@Component
struct ImportPage {
  @State status: string = '';

  async importLocal(): Promise<void> {
    try {
      const documentPicker = new picker.DocumentViewPicker();
      const options = new picker.DocumentSelectOptions();
      options.fileSuffixFilters = ['.txt', '.epub'];
      options.maxSelectNumber = 20;
      const uris: string[] = await documentPicker.select(options);

      const books: Book[] = await ReaderPreferences.getBooks();
      let added: number = 0;
      for (const uri of uris) {
        const fileName: string = uri.substring(uri.lastIndexOf('/') + 1);
        const format: BookFormat = detectFormat(fileName);
        if (format === BookFormat.UNKNOWN) {
          continue; // 不支持 PDF 等格式
        }
        if (books.some((b: Book): boolean => b.uri === uri)) {
          continue;
        }
        const title: string = fileName.substring(0, fileName.lastIndexOf('.'));
        let size: number = 0;
        try {
          size = fs.statSync(uri).size;
        } catch (err) {
          size = 0;
        }
        books.push(Book.fromUri(uri, title, format, size));
        added++;
      }
      if (added > 0) {
        await ReaderPreferences.saveBooks(books);
        this.status = `已导入 ${added} 本`;
      } else {
        this.status = '没有新书可导入';
      }
      promptAction.showToast({ message: this.status });
    } catch (err) {
      this.status = '导入取消或失败';
    }
  }

  build() {
    Column() {
      Row() {
        Image($r('sys.media.ohos_ic_public_back'))
          .width(24).height(24).fillColor(UiStyle.PRIMARY)
          .onClick((): void => { router.back(); })
        Text('导入中心').fontSize(20).fontWeight(FontWeight.Bold)
          .fontColor(UiStyle.PRIMARY).margin({ left: 12 })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 20 })

      Column() {
        Row() {
          Column() {
            Text('从本机导入').fontSize(16).fontWeight(FontWeight.Medium)
            Text('支持 TXT / EPUB').fontSize(12).fontColor(UiStyle.TEXT_SECONDARY).margin({ top: 4 })
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
          Image($r('sys.media.ohos_ic_public_arrow_right')).width(18).height(18)
        }
        .width('100%').padding(16)
        .onClick((): void => { this.importLocal(); })
      }
      .width('100%').backgroundColor(UiStyle.CARD_BG)
      .borderRadius(UiStyle.RADIUS).margin({ bottom: 12 })

      Column() {
        Row() {
          Column() {
            Text('WebDAV 下载恢复').fontSize(16).fontWeight(FontWeight.Medium)
            Text('从备份恢复书架').fontSize(12).fontColor(UiStyle.TEXT_SECONDARY).margin({ top: 4 })
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
          Image($r('sys.media.ohos_ic_public_arrow_right')).width(18).height(18)
        }
        .width('100%').padding(16)
        .onClick((): void => { router.pushUrl({ url: 'ets/pages/WebDavPage' }); })
      }
      .width('100%').backgroundColor(UiStyle.CARD_BG)
      .borderRadius(UiStyle.RADIUS)

      Text('说明：不支持 PDF 格式；OneDrive / 189 天翼云盘暂缓，待后续版本接入。')
        .fontSize(12).fontColor(UiStyle.TEXT_SECONDARY).margin({ top: 24 })

      if (this.status.length > 0) {
        Text(this.status).fontSize(13).fontColor(UiStyle.PRIMARY).margin({ top: 16 })
      }
    }
    .width('100%').height('100%')
    .backgroundColor(UiStyle.PAGE_BG)
    .padding({ left: 16, right: 16 })
  }
}
