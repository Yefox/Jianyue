import router from '@ohos.router';
import promptAction from '@ohos.promptAction';
import { Book, BookFormat } from '../model/Book';
import { Bookmark } from '../model/Bookmark';
import { Chapter, LayoutPage, ParsedBook } from '../model/ReadingContent';
import { ReaderSettings, ReaderTheme, PageTurnMode } from '../model/ReaderSettings';
import { ReaderPreferences } from '../service/ReaderPreferences';
import { BookParser } from '../service/BookParser';
import { LayoutEngine, Viewport } from '../service/LayoutEngine';
import { TtsService, TtsPlayState } from '../service/TtsService';
import { TypesettingPanel } from '../components/TypesettingPanel';
import { UiStyle } from '../common/UiStyle';

interface ReaderParams {
  bookId: string;
  targetChapter?: number;
  targetOffset?: number;
}

@Entry
@Component
struct ReaderPage {
  @State book: Book | null = null;
  private allBooks: Book[] = []; // 书架全量，用于回写进度（避免只存一本书）
  @State parsed: ParsedBook | null = null;
  @State settings: ReaderSettings = ReaderSettings.default();
  @State chapterIndex: number = 0;
  @State pages: LayoutPage[] = [];
  @State pageIndex: number = 0;
  @State showToolbar: boolean = false;
  @State showTypesetting: boolean = false;
  @State showToc: boolean = false;
  @State showTtsBar: boolean = false;
  @State ttsPlaying: boolean = false;
  @State isBookmarked: boolean = false;
  @State viewport: Viewport = { width: 360, height: 720 };
  private targetChapter: number = -1;
  private targetOffset: number = 0;

  async aboutToAppear(): Promise<void> {
    const params = router.getParams() as ReaderParams;
    if (params && params.bookId) {
      const books: Book[] = await ReaderPreferences.getBooks();
      this.allBooks = books;
      const found: Book | undefined = books.find((b: Book): boolean => b.id === params.bookId);
      if (found) {
        this.book = found;
        // 书签跳转优先，否则恢复上次阅读位置
        if (params.targetChapter !== undefined && params.targetChapter >= 0) {
          this.targetChapter = params.targetChapter;
          this.targetOffset = params.targetOffset ?? 0;
          this.chapterIndex = params.targetChapter;
        } else {
          this.chapterIndex = found.lastChapter;
        }
      }
    }
    try {
      this.settings = await ReaderPreferences.getSettings();
      await this.loadContent();
    } catch (err) {
      // 解析/排版任一环节异常都不允许冒泡导致应用闪退
      this.parsed = null;
      this.pages = [];
      this.pageIndex = 0;
    }
  }

  /**
   * 视口尺寸由正文区 onAreaChange 提供（ArkUI 的 Area 单位即 vp，与排版设置一致）。
   * 不使用 window.getWindowProperties()（返回物理像素 px）+ px2vp() 组合：
   * 该组合在异步生命周期里可能抛异常导致页面闪退。
   */
  onViewportChange(width: number, height: number): void {
    if (width <= 0 || height <= 0) {
      return;
    }
    // 尺寸变化很小时忽略，避免频繁重排
    const dw: number = Math.abs(width - this.viewport.width);
    const dh: number = Math.abs(height - this.viewport.height);
    if (dw < 2 && dh < 2) {
      return;
    }
    this.viewport = { width: width, height: height };
    if (this.parsed) {
      this.buildPages();
    }
  }

  /** 加载并排版内容 */
  async loadContent(): Promise<void> {
    if (!this.book) {
      return;
    }
    if (!BookParser.isSupported(this.book.format)) {
      promptAction.showToast({ message: '不支持的格式' });
      return;
    }
    this.parsed = await BookParser.parse(this.book);
    if (this.parsed.chapters.length === 0) {
      promptAction.showToast({ message: '未解析到内容' });
      return;
    }
    if (this.chapterIndex >= this.parsed.chapters.length) {
      this.chapterIndex = 0;
    }
    this.buildPages();
    // 恢复位置：书签跳转 or 上次阅读
    const offset: number = this.targetChapter >= 0 ? this.targetOffset : this.book.lastOffset;
    if (offset > 0) {
      const idx: number = this.pages.findIndex((p: LayoutPage): boolean => p.endOffset >= offset);
      this.pageIndex = idx >= 0 ? idx : 0;
    } else {
      this.pageIndex = 0;
    }
    await this.checkBookmark();
  }

  /** 对当前章节分页 */
  buildPages(): void {
    if (!this.parsed || this.parsed.chapters.length === 0) {
      return;
    }
    if (this.chapterIndex < 0 || this.chapterIndex >= this.parsed.chapters.length) {
      this.chapterIndex = 0;
    }
    const chapter: Chapter = this.parsed.chapters[this.chapterIndex];
    this.pages = LayoutEngine.paginate(chapter.text, this.settings, this.viewport);
    if (this.pageIndex >= this.pages.length) {
      this.pageIndex = 0;
    }
  }

  /** 设置变更后重新排版 */
  async onSettingsChanged(newSettings: ReaderSettings): Promise<void> {
    this.settings = newSettings;
    await ReaderPreferences.saveSettings(this.settings);
    this.buildPages();
  }

  /** 翻页 */
  turnPage(delta: number): void {
    const next: number = this.pageIndex + delta;
    if (next < 0) {
      // 上一章
      if (this.chapterIndex > 0 && this.parsed) {
        this.chapterIndex--;
        this.pageIndex = 0;
        this.buildPages();
        this.pageIndex = this.pages.length - 1;
        this.saveProgress();
      }
      return;
    }
    if (next >= this.pages.length) {
      // 下一章
      if (this.parsed && this.chapterIndex < this.parsed.chapters.length - 1) {
        this.chapterIndex++;
        this.pageIndex = 0;
        this.buildPages();
        this.saveProgress();
      }
      return;
    }
    this.pageIndex = next;
    this.saveProgress();
  }

  /** 保存阅读进度 */
  saveProgress(): void {
    if (!this.book || !this.parsed) {
      return;
    }
    const page: LayoutPage = this.pages[this.pageIndex];
    this.book.lastChapter = this.chapterIndex;
    this.book.lastOffset = page ? page.startOffset : 0;
    const chapter: Chapter = this.parsed.chapters[this.chapterIndex];
    this.book.progress = LayoutEngine.progressOf(
      this.chapterIndex,
      this.parsed.chapters.length,
      page ? page.startOffset : 0,
      chapter.text.length
    );
    this.book.lastReadAt = Date.now();
    // 回写全量书架：找到对应项更新，避免覆盖其他书
    const idx: number = this.allBooks.findIndex((b: Book): boolean => b.id === this.book!.id);
    if (idx >= 0) {
      this.allBooks.splice(idx, 1, this.book);
    } else {
      this.allBooks.push(this.book);
    }
    ReaderPreferences.saveBooks(this.allBooks);
  }

  /** 添加/删除书签 */
  async toggleBookmark(): Promise<void> {
    if (!this.book) {
      return;
    }
    const bookmarks: Bookmark[] = await ReaderPreferences.getBookmarks();
    const page: LayoutPage = this.pages[this.pageIndex];
    const offset: number = page ? page.startOffset : 0;
    const exist: number = bookmarks.findIndex((bm: Bookmark): boolean =>
      bm.bookId === this.book!.id && bm.chapterIndex === this.chapterIndex && bm.charOffset === offset);
    if (exist >= 0) {
      bookmarks.splice(exist, 1);
      this.isBookmarked = false;
      promptAction.showToast({ message: '已删除书签' });
    } else {
      const excerpt: string = page ? page.content.replace(/\n/g, ' ').substring(0, 30) : '';
      bookmarks.push(Bookmark.create(this.book.id, this.chapterIndex, offset, excerpt));
      this.isBookmarked = true;
      promptAction.showToast({ message: '已添加书签' });
    }
    await ReaderPreferences.saveBookmarks(bookmarks);
  }

  async checkBookmark(): Promise<void> {
    if (!this.book) {
      return;
    }
    const bookmarks: Bookmark[] = await ReaderPreferences.getBookmarks();
    const page: LayoutPage = this.pages[this.pageIndex];
    const offset: number = page ? page.startOffset : 0;
    this.isBookmarked = bookmarks.some((bm: Bookmark): boolean =>
      bm.bookId === this.book!.id && bm.chapterIndex === this.chapterIndex && bm.charOffset === offset);
  }

  /** 打开目录抽屉 */
  toggleToc(): void {
    this.showToc = !this.showToc;
  }

  /** 跳到指定章节 */
  jumpToChapter(index: number): void {
    this.chapterIndex = index;
    this.pageIndex = 0;
    this.buildPages();
    this.showToc = false;
    this.saveProgress();
  }

  /** 听书：朗读当前页 */
  toggleTts(): void {
    if (this.ttsPlaying) {
      TtsService.pause();
      this.ttsPlaying = false;
    } else {
      const page: LayoutPage = this.pages[this.pageIndex];
      TtsService.speak(page ? page.content : '');
      this.ttsPlaying = true;
      this.showTtsBar = true;
    }
  }

  build() {
    Stack() {
      // 主体纵向布局：顶部工具栏 / 正文 / 底部工具栏三者各占其位、互不遮挡。
      // 说明：此前为规避闪退回退成"扁平 Stack + 绝对定位工具栏"，但闪退真因是
      // JSON.parse 丢失原型方法（已修复），工具栏绝对定位会盖住章节标题，故恢复此结构。
      Column() {
        if (this.showToolbar) {
          this.TopToolbar()
        }

        // 正文区占满剩余空间，onAreaChange 拿到的即扣除工具栏后的真实 vp 尺寸
        Column() {
          if (this.parsed && this.parsed.chapters.length > 0) {
            this.ContentArea()
          } else {
            Text('正在解析…')
              .fontSize(16)
              .fontColor(UiStyle.TEXT_SECONDARY)
          }
        }
        .width('100%')
        .layoutWeight(1)
        .onAreaChange((oldValue: Area, newValue: Area): void => {
          this.onViewportChange(Number(newValue.width), Number(newValue.height));
        })
        .onClick((event: ClickEvent): void => {
          // 点击分区：左 1/3 上一页、右 1/3 下一页、中间 1/3 唤出/隐藏工具栏。
          // 翻页与工具栏各走不同区域，避免"点翻页却弹出设置"的冲突。
          const w: number = this.viewport.width;
          const x: number = event.x;
          if (w <= 0 || x < 0 || x > w) {
            // 坐标异常时退化为切换工具栏，保证仍可唤出菜单
            this.showToolbar = !this.showToolbar;
            if (!this.showToolbar) {
              this.showTypesetting = false;
            }
            return;
          }
          const third: number = w / 3;
          if (x < third) {
            // 左侧：上一页（仅横向翻页模式，竖向模式点击不翻页）
            if (this.settings.pageTurnMode === PageTurnMode.HORIZONTAL) {
              this.turnPage(-1);
            }
          } else if (x > third * 2) {
            // 右侧：下一页
            if (this.settings.pageTurnMode === PageTurnMode.HORIZONTAL) {
              this.turnPage(1);
            }
          } else {
            // 中间：唤出/隐藏工具栏
            this.showToolbar = !this.showToolbar;
            if (!this.showToolbar) {
              this.showTypesetting = false;
            }
          }
        })
        .gesture(
          PanGesture({ direction: PanDirection.Horizontal, distance: 40 })
            .onActionEnd((event: GestureEvent): void => {
              if (this.settings.pageTurnMode === PageTurnMode.HORIZONTAL) {
                this.turnPage(event.offsetX < 0 ? 1 : -1);
              }
            })
        )

        if (this.showToolbar) {
          this.BottomBar()
        }
      }
      .width('100%')
      .height('100%')

      // 亮度遮罩：仅覆盖正文，不拦截点击，不盖住设置/目录等面板
      if (this.settings.brightness < 100) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor(Color.Black)
          .opacity((100 - this.settings.brightness) / 100 * 0.7)
          .hitTestBehavior(HitTestMode.Transparent)
      }

      // 以下为悬浮覆盖层，叠在最上层
      if (this.showTypesetting) {
        this.TypesettingOverlay()
      }
      if (this.showToc) {
        this.TocDrawer()
      }
      if (this.showTtsBar) {
        this.TtsBar()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.settings.backgroundColor())
  }

  @Builder
  ContentArea() {
    Column() {
      // 章节标题
      if (this.parsed && this.chapterIndex < this.parsed.chapters.length) {
        Text(this.parsed.chapters[this.chapterIndex].title)
          .fontSize(this.settings.fontSize + 4)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.settings.textColor())
          .margin({ bottom: 12 })
      }
      // 正文
      if (this.pageIndex < this.pages.length) {
        Text(this.pages[this.pageIndex].content)
          .fontSize(this.settings.fontSize)
          .lineHeight(this.settings.fontSize * this.settings.lineHeight)
          .fontColor(this.settings.textColor())
          .letterSpacing(this.settings.letterSpacing)
          .textAlign(TextAlign.Start)
          .width('100%')
      }
      Blank()
      // 页码
      Text(`${this.pageIndex + 1} / ${this.pages.length}`)
        .fontSize(12)
        .fontColor(this.settings.textColor())
        .opacity(0.5)
        .margin({ top: 12 })
    }
    .width('100%')
    .height('100%')
    .padding({
      left: this.settings.marginHorizontal,
      right: this.settings.marginHorizontal,
      top: this.settings.marginVertical,
      bottom: this.settings.marginVertical
    })
  }

  @Builder
  TopToolbar() {
    Column() {
      Row() {
        Image($r('app.media.ohos_ic_public_back'))
          .width(24)
          .height(24)
          .fillColor(this.settings.textColor())
          .onClick((): void => {
            router.back();
          })
        Blank()
        Text(this.book ? this.book.title : '')
          .fontSize(16)
          .fontColor(this.settings.textColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
          .margin({ left: 12, right: 12 })
        // 书签
        Image(this.isBookmarked ? $r('app.media.ohos_ic_public_favorite_sel') : $r('app.media.ohos_ic_public_favorite'))
          .width(24)
          .height(24)
          .fillColor(this.isBookmarked ? UiStyle.ACCENT : this.settings.textColor())
          .onClick((): void => {
            this.toggleBookmark();
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 12 })
    }
    .width('100%')
    .backgroundColor(this.settings.backgroundColor())
    .shadow({ radius: 8, color: '#33000000', offsetY: 2 })
  }

  @Builder
  BottomBar() {
    Row() {
      Button('目录')
        .onClick((): void => { this.toggleToc(); })
      Button('排版')
        .onClick((): void => { this.showTypesetting = true; })
      Button(this.ttsPlaying ? '暂停朗读' : '听书')
        .onClick((): void => { this.toggleTts(); })
      Button(this.isBookmarked ? '取消书签' : '加书签')
        .onClick((): void => { this.toggleBookmark(); })
    }
    .width('100%')
    .justifyContent(FlexAlign.SpaceEvenly)
    .padding({ top: 12, bottom: 12 })
    .backgroundColor(this.settings.backgroundColor())
  }

  @Builder
  TypesettingOverlay() {
    Column() {
      TypesettingPanel({
        settings: this.settings,
        onSettingsChanged: (s: ReaderSettings): void => {
          this.onSettingsChanged(s);
        },
        onClose: (): void => {
          this.showTypesetting = false;
        }
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#99000000')
    .justifyContent(FlexAlign.End)
    .onClick((): void => {
      this.showTypesetting = false;
    })
  }

  @Builder
  TocDrawer() {
    Row() {
      Column() {
        Row() {
          Text('目录')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.settings.textColor())
          Blank()
          Image($r('app.media.ohos_ic_public_close'))
            .width(20)
            .height(20)
            .fillColor(this.settings.textColor())
            .onClick((): void => { this.showToc = false; })
        }
        .width('100%')
        .padding({ bottom: 16 })

        if (this.parsed) {
          List() {
            ForEach(this.parsed.chapters, (chapter: Chapter): void => {
              ListItem() {
                Row() {
                  Text(chapter.title)
                    .fontSize(15)
                    .fontColor(chapter.index === this.chapterIndex ? UiStyle.ACCENT : this.settings.textColor())
                }
                .width('100%')
                .padding({ top: 12, bottom: 12 })
                .onClick((): void => {
                  this.jumpToChapter(chapter.index);
                })
              }
            }, (chapter: Chapter): string => chapter.index.toString())
          }
          .width('100%')
          .layoutWeight(1)
        }
      }
      .width('78%')
      .height('100%')
      .padding(16)
      .backgroundColor(this.settings.backgroundColor())
      Blank()
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#66000000')
  }

  @Builder
  TtsBar() {
    Row() {
      Text(this.ttsPlaying ? '朗读中' : '已暂停')
        .fontSize(14)
        .fontColor(Color.White)
      Blank()
      Text(`语速 ${TtsService.getState().speed.toFixed(1)}x`)
        .fontSize(12)
        .fontColor(Color.White)
        .onClick((): void => {
          TtsService.setSpeed(TtsService.getState().speed + 0.1);
        })
      Button('关闭')
        .onClick((): void => {
          TtsService.stop();
          this.ttsPlaying = false;
          this.showTtsBar = false;
        })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 10, bottom: 10 })
    .backgroundColor('#333333')
  }
}
