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
  @State progressValue: number = 0;
  @State showToolbar: boolean = false;
  @State showTypesetting: boolean = false;
  @State brightnessPanel: boolean = false;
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
    this.progressValue = this.overallProgress();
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
    this.progressValue = this.overallProgress();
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

  /**
   * 全书阅读进度（0~100），按字符数加权，跨章节统一。
   * 当前字符位置 = 前面各章字数之和 + 本章当前页起始偏移。
   */
  overallProgress(): number {
    if (!this.parsed || this.parsed.chapters.length === 0) {
      return 0;
    }
    const total: number = this.parsed.totalChars();
    if (total <= 0) {
      return 0;
    }
    let before: number = 0;
    for (let i: number = 0; i < this.chapterIndex && i < this.parsed.chapters.length; i++) {
      before += this.parsed.chapters[i].text.length;
    }
    const page: LayoutPage = this.pages[this.pageIndex];
    const offset: number = page ? page.startOffset : 0;
    return Math.max(0, Math.min(100, (before + offset) / total * 100));
  }

  /** 拖动进度条：按百分比定位到对应章节与页 */
  seekTo(percent: number): void {
    if (!this.parsed || this.parsed.chapters.length === 0) {
      return;
    }
    const total: number = this.parsed.totalChars();
    if (total <= 0) {
      return;
    }
    const targetChars: number = total * (Math.max(0, Math.min(100, percent)) / 100);
    let acc: number = 0;
    let chapter: number = 0;
    let inChapter: number = 0;
    for (let i: number = 0; i < this.parsed.chapters.length; i++) {
      const len: number = this.parsed.chapters[i].text.length;
      if (acc + len > targetChars) {
        chapter = i;
        inChapter = targetChars - acc;
        break;
      }
      acc += len;
      chapter = i;
    }
    this.chapterIndex = chapter;
    this.buildPages();
    // 在目标章内按字符偏移找页
    let idx: number = this.pages.findIndex((p: LayoutPage): boolean => p.endOffset >= inChapter);
    if (idx < 0) {
      idx = this.pages.length > 0 ? this.pages.length - 1 : 0;
    }
    this.pageIndex = idx;
    this.checkBookmark();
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
      if (this.brightnessPanel) {
        this.BrightnessOverlay()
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
        // 听书（移自底栏，底栏改为参考图的5图标布局）
        Text('听')
          .fontSize(15)
          .fontColor(this.ttsPlaying ? UiStyle.ACCENT : this.settings.textColor())
          .width(24)
          .textAlign(TextAlign.Center)
          .onClick((): void => { this.toggleTts(); })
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
    Column() {
      // 进度条：上一页 / 滑条 / 下一页（参考阅读器底部进度控制）
      Row() {
        Text('<')
          .fontSize(22)
          .fontColor(this.settings.textColor())
          .width(40)
          .textAlign(TextAlign.Center)
          .onClick((): void => { this.turnPage(-1); })
        Slider({
          value: this.progressValue,
          min: 0,
          max: 100,
          step: 0.1,
          style: SliderStyle.OutSet
        })
          .layoutWeight(1)
          .selectedColor(UiStyle.ACCENT)
          .trackColor('#D8D8D8')
          .onChange((value: number, mode: SliderChangeMode): void => {
            this.progressValue = value;
            if (mode === SliderChangeMode.End) {
              this.seekTo(value);
            }
          })
        Text('>')
          .fontSize(22)
          .fontColor(this.settings.textColor())
          .width(40)
          .textAlign(TextAlign.Center)
          .onClick((): void => { this.turnPage(1); })
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 6 })

      // 5 图标工具栏：目录 / 书架 / 亮度 / 排版 / 设置
      Row() {
        Column() {
          Image($r('app.media.ohos_ic_public_list')).width(24).height(24).fillColor(this.settings.textColor())
          Text('目录').fontSize(11).fontColor(this.settings.textColor()).margin({ top: 4 })
        }.onClick((): void => { this.toggleToc(); })

        Column() {
          Image($r('app.media.ohos_ic_public_book')).width(24).height(24).fillColor(this.settings.textColor())
          Text('书架').fontSize(11).fontColor(this.settings.textColor()).margin({ top: 4 })
        }.onClick((): void => { router.back(); })

        Column() {
          Image($r('app.media.ohos_ic_public_brightness')).width(24).height(24).fillColor(this.settings.textColor())
          Text('亮度').fontSize(11).fontColor(this.settings.textColor()).margin({ top: 4 })
        }.onClick((): void => { this.brightnessPanel = true; })

        Column() {
          Image($r('app.media.ohos_ic_public_font')).width(24).height(24).fillColor(this.settings.textColor())
          Text('排版').fontSize(11).fontColor(this.settings.textColor()).margin({ top: 4 })
        }.onClick((): void => { this.showTypesetting = true; })

        Column() {
          Image($r('app.media.ohos_ic_public_settings')).width(24).height(24).fillColor(this.settings.textColor())
          Text('设置').fontSize(11).fontColor(this.settings.textColor()).margin({ top: 4 })
        }.onClick((): void => { router.pushUrl({ url: 'pages/SettingsPage' }); })
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceEvenly)
      .padding({ top: 8, bottom: 14 })
    }
    .width('100%')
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

  /** 亮度面板（参考阅读器：日间/夜间/自动 + 亮度滑块 + 跟随系统） */
  @Builder
  BrightnessOverlay() {
    Column() {
      Column() {
        Row() {
          Text('亮度设置').fontSize(18).fontWeight(FontWeight.Bold)
          Blank()
          Image($r('app.media.ohos_ic_public_close')).width(22).height(22)
            .onClick((): void => { this.brightnessPanel = false; })
        }.width('100%').padding({ left: 20, right: 20, top: 16, bottom: 12 })

        Row() {
          Button('日间')
            .fontSize(14).layoutWeight(1)
            .backgroundColor(this.settings.theme === ReaderTheme.LIGHT ? UiStyle.PRIMARY : '#E8E8E8')
            .fontColor(this.settings.theme === ReaderTheme.LIGHT ? Color.White : '#333333')
            .onClick((): void => { this.applyTheme(ReaderTheme.LIGHT); })
          Button('夜间')
            .fontSize(14).layoutWeight(1)
            .backgroundColor(this.settings.theme === ReaderTheme.DARK ? UiStyle.PRIMARY : '#E8E8E8')
            .fontColor(this.settings.theme === ReaderTheme.DARK ? Color.White : '#333333')
            .margin({ left: 8 })
            .onClick((): void => { this.applyTheme(ReaderTheme.DARK); })
        }.width('100%').padding({ left: 20, right: 20, top: 8 })

        Column() {
          Row() {
            Text('亮度').fontSize(15).width(60)
            Blank()
            Text(`${this.settings.brightness}%`).fontSize(13).fontColor(UiStyle.TEXT_SECONDARY)
          }.width('100%')
          Slider({ value: this.settings.brightness, min: 20, max: 100, step: 1 })
            .width('100%')
            .selectedColor(UiStyle.ACCENT)
            .onChange((value: number): void => { this.changeBrightness(value); })
        }.width('100%').padding({ left: 20, right: 20, top: 20, bottom: 24 })
      }
      .width('100%')
      .backgroundColor(Color.White)
      .borderRadius({ topLeft: 20, topRight: 20 })
      .onClick((): void => {}) // 阻止冒泡到遮罩
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#99000000')
    .justifyContent(FlexAlign.End)
    .onClick((): void => { this.brightnessPanel = false; })
  }

  /** 应用主题（亮度面板内快捷切换） */
  applyTheme(theme: ReaderTheme): void {
    const copy: ReaderSettings = this.copySettings();
    copy.theme = theme;
    this.onSettingsChanged(copy);
  }

  /** 修改亮度并持久化 */
  changeBrightness(value: number): void {
    const copy: ReaderSettings = this.copySettings();
    copy.brightness = value;
    this.onSettingsChanged(copy);
  }

  /** 复制当前设置（逐字段，避免引用共享） */
  copySettings(): ReaderSettings {
    const c: ReaderSettings = ReaderSettings.default();
    c.fontSize = this.settings.fontSize;
    c.lineHeight = this.settings.lineHeight;
    c.paragraphGap = this.settings.paragraphGap;
    c.firstLineIndent = this.settings.firstLineIndent;
    c.marginHorizontal = this.settings.marginHorizontal;
    c.marginVertical = this.settings.marginVertical;
    c.letterSpacing = this.settings.letterSpacing;
    c.fontName = this.settings.fontName;
    c.theme = this.settings.theme;
    c.pageTurnMode = this.settings.pageTurnMode;
    c.brightness = this.settings.brightness;
    return c;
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
