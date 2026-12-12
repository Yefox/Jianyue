import { Book, BookFormat, detectFormat } from '../model/Book';
import { ReaderPreferences } from '../service/ReaderPreferences';
import { UiStyle } from '../common/UiStyle';
import router from '@ohos.router';
import picker from '@ohos.file.picker';
import fs from '@ohos.file.fs';
import promptAction from '@ohos.promptAction';
import { BookmarkPage } from './BookmarkPage';
import { SettingsPage } from './SettingsPage';

@Entry
@Component
struct ShelfPage {
  @State books: Book[] = [];
  @State currentTab: number = 0;
  @State isLoading: boolean = true;

  aboutToAppear(): void {
    this.loadBooks();
  }

  /** 从本地偏好加载书架；首次启动（书架为空）注入内置示例书 */
  async loadBooks(): Promise<void> {
    const list: Book[] = await ReaderPreferences.getBooks();
    if (list.length === 0) {
      // 内置示例书《天之下》：让用户打开 App 即可看到效果，可自行删除
      const sample = Book.fromUri('rawfile:sample_tianxia.txt', '天之下（示例）', BookFormat.TXT, 3975357);
      list.push(sample);
      await ReaderPreferences.saveBooks(list);
    }
    // 置顶优先，其次按最近阅读
    list.sort((a: Book, b: Book): number => {
      if (a.pinned !== b.pinned) {
        return a.pinned ? -1 : 1;
      }
      return b.lastReadAt - a.lastReadAt;
    });
    this.books = list;
    this.isLoading = false;
  }

  /** 导入书籍：系统文件选择器（不申请"所有文件访问"权限） */
  async importBooks(): Promise<void> {
    try {
      const documentPicker = new picker.DocumentViewPicker();
      const options = new picker.DocumentSelectOptions();
      options.fileSuffixFilters = ['.txt', '.epub'];
      options.maxSelectNumber = 10;
      const uris: string[] = await documentPicker.select(options);

      let added: number = 0;
      for (const uri of uris) {
        const fileName: string = uri.substring(uri.lastIndexOf('/') + 1);
        const format: BookFormat = detectFormat(fileName);
        if (format === BookFormat.UNKNOWN) {
          continue; // PDF 等不支持格式直接跳过
        }
        const title: string = fileName.substring(0, fileName.lastIndexOf('.'));
        const existIndex: number = this.books.findIndex((b: Book): boolean => b.uri === uri);
        if (existIndex >= 0) {
          continue; // 已导入
        }
        let size: number = 0;
        try {
          size = fs.statSync(uri).size;
        } catch (err) {
          size = 0;
        }
        this.books.push(Book.fromUri(uri, title, format, size));
        added++;
      }
      if (added > 0) {
        await ReaderPreferences.saveBooks(this.books);
        promptAction.showToast({ message: `已导入 ${added} 本` });
      }
    } catch (err) {
      promptAction.showToast({ message: '导入取消或失败' });
    }
  }

  /** 打开阅读页 */
  openBook(book: Book): void {
    book.lastReadAt = Date.now();
    ReaderPreferences.saveBooks(this.books);
    router.pushUrl({
      url: 'pages/ReaderPage',
      params: { bookId: book.id }
    });
  }

  /** 切换置顶 */
  async togglePin(book: Book): Promise<void> {
    book.pinned = !book.pinned;
    await ReaderPreferences.saveBooks(this.books);
    await this.loadBooks();
  }

  /** 删除书籍 */
  async removeBook(book: Book): Promise<void> {
    const index: number = this.books.findIndex((b: Book): boolean => b.id === book.id);
    if (index >= 0) {
      this.books.splice(index, 1);
      await ReaderPreferences.saveBooks(this.books);
      promptAction.showToast({ message: '已从书架移除' });
    }
  }

  build() {
    Stack() {
      Tabs({ barPosition: BarPosition.End, index: this.currentTab }) {
        TabContent() {
          this.ShelfContent()
        }
        .tabBar(this.TabItem($r('app.string.tab_shelf'), 0, 'book'))

        TabContent() {
          BookmarkPage()
        }
        .tabBar(this.TabItem($r('app.string.tab_bookmark'), 1, 'bookmark'))

        TabContent() {
          SettingsPage()
        }
        .tabBar(this.TabItem($r('app.string.tab_settings'), 2, 'settings'))
      }
      .width('100%')
      .height('100%')
      .barHeight(60)
      .onChange((index: number): void => {
        this.currentTab = index;
      })
      .backgroundColor(UiStyle.PAGE_BG)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  TabItem(label: Resource, index: number, icon: string) {
    Column() {
      Image(this.iconFor(icon, this.currentTab === index))
        .width(24)
        .height(24)
      Text(label)
        .fontSize(11)
        .fontColor(this.currentTab === index ? UiStyle.PRIMARY : UiStyle.TEXT_SECONDARY)
        .margin({ top: 2 })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }

  iconFor(name: string, active: boolean): Resource {
    // 使用系统符号图标（symbol），无激活态时用描边样式名
    if (name === 'book') {
      return active ? $r('app.media.ohos_ic_public_book') : $r('app.media.ohos_ic_public_book');
    }
    if (name === 'bookmark') {
      return $r('app.media.ohos_ic_public_favorite');
    }
    return $r('app.media.ohos_ic_public_settings');
  }

  @Builder
  ShelfContent() {
    Column() {
      // 顶部标题栏
      Row() {
        Text('简阅')
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .fontColor(UiStyle.PRIMARY)
        Blank()
        if (this.books.length > 0) {
          Text(`${this.books.length} 本`)
            .fontSize(13)
            .fontColor(UiStyle.TEXT_SECONDARY)
            .margin({ right: 12 })
        }
        Button() {
          Image($r('app.media.ohos_ic_public_add'))
            .width(20)
            .height(20)
            .fillColor(Color.White)
        }
        .width(40)
        .height(40)
        .borderRadius(20)
        .backgroundColor(UiStyle.PRIMARY)
        .onClick((): void => {
          this.importBooks();
        })
      }
      .width('100%')
      .padding({ left: UiStyle.PADDING, right: UiStyle.PADDING, top: 12, bottom: 12 })

      // 书架列表 / 空状态
      if (this.books.length === 0 && !this.isLoading) {
        Column() {
          Image($r('app.media.ohos_ic_public_book'))
            .width(64)
            .height(64)
            .opacity(0.4)
          Text($r('app.string.empty_shelf'))
            .fontSize(15)
            .fontColor(UiStyle.TEXT_SECONDARY)
            .margin({ top: 16 })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        List() {
          ForEach(this.books, (book: Book): void => {
            ListItem() {
              this.BookRow(book)
            }
          }, (book: Book): string => book.id)
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: UiStyle.PADDING, right: UiStyle.PADDING })
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  BookRow(book: Book) {
    Row() {
      // 封面占位（首字母色块）
      Column() {
        Text(book.title.substring(0, 1))
          .fontSize(28)
          .fontColor(Color.White)
      }
      .width(56)
      .height(76)
      .borderRadius(6)
      .backgroundColor(book.format === BookFormat.EPUB ? UiStyle.ACCENT : UiStyle.PRIMARY)
      .justifyContent(FlexAlign.Center)

      Column() {
        Text(book.title)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(book.format.toUpperCase() + '  ·  ' + (book.size > 0 ? (book.size / 1024).toFixed(0) + ' KB' : '本地文件'))
          .fontSize(12)
          .fontColor(UiStyle.TEXT_SECONDARY)
          .margin({ top: 6 })
        // 进度条
        Row() {
          Row()
            .width(`${book.progress * 100}%`)
            .height(4)
            .borderRadius(2)
            .backgroundColor(UiStyle.ACCENT)
        }
        .width('100%')
        .height(4)
        .backgroundColor('#ECECEC')
        .borderRadius(2)
        .margin({ top: 8 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .margin({ left: 14 })

      // 置顶标记
      if (book.pinned) {
        Text('置顶')
          .fontSize(11)
          .fontColor(UiStyle.PRIMARY)
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          .border({ width: 1, color: UiStyle.PRIMARY, radius: 4 })
      }
    }
    .width('100%')
    .padding(12)
    .backgroundColor(UiStyle.CARD_BG)
    .borderRadius(UiStyle.RADIUS)
    .margin({ bottom: 10 })
    .onClick((): void => {
      this.openBook(book);
    })
    .gesture(
      LongPressGesture().onAction((): void => {
        promptAction.showActionMenu({
          title: book.title,
          buttons: [
            { text: book.pinned ? '取消置顶' : '置顶', color: '#000000' },
            { text: '移除', color: UiStyle.DANGER.toString() }
          ]
        }, (err: Error, data: promptAction.ActionMenuSuccessResponse): void => {
          if (!err && data) {
            if (data.index === 0) {
              this.togglePin(book);
            } else if (data.index === 1) {
              this.removeBook(book);
            }
          }
        })
      })
    )
  }
}
