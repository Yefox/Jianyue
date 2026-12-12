import { Book } from '../model/Book';
import { Bookmark } from '../model/Bookmark';
import { ReaderPreferences } from '../service/ReaderPreferences';
import { UiStyle } from '../common/UiStyle';
import router from '@ohos.router';
import promptAction from '@ohos.promptAction';

/**
 * 书签页（笔记类只保留书签）
 * 按书分组展示，支持跳转原文、删除
 */
@Entry
@Component
export struct BookmarkPage {
  @State bookmarks: Bookmark[] = [];
  @State books: Book[] = [];

  aboutToAppear(): void {
    this.loadData();
  }

  async loadData(): Promise<void> {
    this.bookmarks = await ReaderPreferences.getBookmarks();
    this.books = await ReaderPreferences.getBooks();
    this.bookmarks.sort((a: Bookmark, b: Bookmark): number => b.createdAt - a.createdAt);
  }

  bookTitle(bookId: string): string {
    const found: Book | undefined = this.books.find((b: Book): boolean => b.id === bookId);
    return found ? found.title : '未知书籍';
  }

  /** 跳转原文：打开阅读页（阅读页会按书签 offset 定位由 ReaderPage 处理） */
  openBookmark(bm: Bookmark): void {
    router.pushUrl({
      url: 'pages/ReaderPage',
      params: {
        bookId: bm.bookId,
        targetChapter: bm.chapterIndex,
        targetOffset: bm.charOffset
      }
    });
  }

  async removeBookmark(bm: Bookmark): Promise<void> {
    const index: number = this.bookmarks.findIndex((b: Bookmark): boolean => b.id === bm.id);
    if (index >= 0) {
      this.bookmarks.splice(index, 1);
      await ReaderPreferences.saveBookmarks(this.bookmarks);
      promptAction.showToast({ message: '已删除书签' });
    }
  }

  build() {
    Column() {
      Text('书签')
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .fontColor(UiStyle.PRIMARY)
        .width('100%')
        .padding({ left: 16, top: 16, bottom: 12 })

      if (this.bookmarks.length === 0) {
        Column() {
          Image($r('app.media.ohos_ic_public_favorite'))
            .width(56)
            .height(56)
            .opacity(0.4)
          Text('暂无书签')
            .fontSize(15)
            .fontColor(UiStyle.TEXT_SECONDARY)
            .margin({ top: 12 })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        List() {
          ForEach(this.bookmarks, (bm: Bookmark): void => {
            ListItem() {
              Row() {
                Column() {
                  Text(this.bookTitle(bm.bookId))
                    .fontSize(15)
                    .fontWeight(FontWeight.Medium)
                  Text(bm.excerpt)
                    .fontSize(12)
                    .fontColor(UiStyle.TEXT_SECONDARY)
                    .maxLines(2)
                    .margin({ top: 6 })
                  Text(`第 ${bm.chapterIndex + 1} 章 · ${new Date(bm.createdAt).toLocaleDateString()}`)
                    .fontSize(11)
                    .fontColor(UiStyle.TEXT_SECONDARY)
                    .margin({ top: 6 })
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)

                Button('删除')
                  .fontSize(12)
                  .backgroundColor('#F5F5F5')
                  .fontColor(UiStyle.DANGER)
                  .onClick((): void => { this.removeBookmark(bm); })
              }
              .width('100%')
              .padding(14)
              .backgroundColor(UiStyle.CARD_BG)
              .borderRadius(UiStyle.RADIUS)
              .margin({ bottom: 10 })
              .onClick((): void => { this.openBookmark(bm); })
            }
          }, (bm: Bookmark): string => bm.id)
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: 16, right: 16 })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(UiStyle.PAGE_BG)
  }
}
