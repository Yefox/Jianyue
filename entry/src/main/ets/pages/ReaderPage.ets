import router from '@ohos.router';
import promptAction from '@ohos.promptAction';
import window from '@ohos.window';
import { Book, BookFormat } from '../model/Book';
import { Bookmark } from '../model/Bookmark';
import { Chapter, LayoutPage, ParsedBook } from '../model/ReadingContent';
import { ReaderSettings, PageTurnMode } from '../model/ReaderSettings';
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
  @State showToc: boolean = false;
  @State showTtsPanel: boolean = false;
  @State ttsPlaying: boolean = false;
  @State isBookmarked: boolean = false;
  @State viewport: Viewport = { width: 360, height: 720 };
  private targetChapter: number = -1;
  private targetOffset: number = 0;
  private sysWindow: window.Window | null = null;

  /**
   * 让系统状态栏/导航栏背景跟随阅读主题，与正文背景融为一体。
   * 图标色用正文色：浅色主题正文深→深色图标，暗灰主题正文浅→浅色图标。
   */
  private async applySystemBarColor(): Promise<void> {
    try {
      if (!this.sysWindow) {
        this.sysWindow = await window.getLastWindow(getContext(this));
      }
      const bg: string = this.settings.backgroundColor();
      const fg: string = this.settings.textColor();
      await this.sysWindow.setWindowSystemBarProperties({
        statusBarColor: bg,
        statusBarContentColor: fg,
        navigationBarColor: bg,
        navigationBarContentColor: fg
      });
    } catch (err) {
      // 系统栏设色失败不应影响阅读，静默忽略
    }
  }

  /** 退出阅读页时恢复系统栏默认白色（书架等页面是浅色背景） */
  private async restoreSystemBarColor(): Promise<void> {
    try {
      if (!this.sysWindow) {
        return;
      }
      await this.sysWindow.setWindowSystemBarProperties({
        statusBarColor: '#FFFFFF',
        statusBarContentColor: '#2B2B2B',
        navigationBarColor: '#FFFFFF',
        navigationBarContentColor: '#2B2B2B'
      });
    } catch (err) {
      // 静默忽略
    }
  }

  async aboutToAppear(): Promise<void> {
    // 朗读状态回调：引擎读完/出错时自动复位按钮，避免面板一直显示"暂停"
    TtsService.setPlayStateListener((playing: boolean): void => {
      this.ttsPlaying = playing;
    });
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
      await this.applySystemBarColor();
      await this.loadContent();
    } catch (err) {
      // 解析/排版任一环节异常都不允许冒泡导致应用闪退
      this.parsed = null;
      this.pages = [];
      this.pageIndex = 0;
    }
  }

  aboutToDisappear(): void {
    // 停止朗读并释放引擎，避免占用系统 TTS 实例名额、回调泄漏到已销毁页面
    TtsService.setPlayStateListener(undefined);
    TtsService.release();
    // 恢复系统栏默认色，避免书架等页面跟随阅读主题
    this.restoreSystemBarColor();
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
    await this.applySystemBarColor();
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

  /** 当前章节名（顶部工具栏显示，正文不再重复显示） */
  currentChapterTitle(): string {
    if (this.parsed && this.chapterIndex >= 0 && this.chapterIndex < this.parsed.chapters.length) {
      return this.parsed.chapters[this.chapterIndex].title;
    }
    return '';
  }

  /** 听书：播放 / 暂停 / 继续（暂停后再点从断点续读，读完后再点从头读） */
  toggleTts(): void {
    const state: TtsPlayState = TtsService.getState().playState;
    if (state === TtsPlayState.PLAYING) {
      TtsService.pause();
    } else if (state === TtsPlayState.PAUSED) {
      TtsService.resume();
    } else {
      const page: LayoutPage = this.pages[this.pageIndex];
      TtsService.speak(page ? page.content : '');
    }
    // ttsPlaying 由 TtsService 状态回调同步，此处不再手动赋值
  }

  /** 听书：切到上一章/下一章并朗读 */
  ttsJumpChapter(delta: number): void {
    if (!this.parsed) {
      return;
    }
    const target: number = this.chapterIndex + delta;
    if (target < 0 || target >= this.parsed.chapters.length) {
      return;
    }
    this.jumpToChapter(target);
    const page: LayoutPage = this.pages[this.pageIndex];
    TtsService.speak(page ? page.content : '');
    // ttsPlaying 由 TtsService 状态回调同步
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

      // 页码：固定在页面最底部，不占正文排版空间，不拦截点击
      Text(`${this.pageIndex + 1} / ${this.pages.length}`)
        .fontSize(12)
        .fontColor(this.settings.textColor())
        .opacity(0.5)
        .width('100%')
        .textAlign(TextAlign.Center)
        .position({ x: 0, y: '100%' })
        .markAnchor({ x: 0, y: '100%' })
        .margin({ bottom: 6 })
        .hitTestBehavior(HitTestMode.Transparent)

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
      if (this.showTtsPanel) {
        this.TtsPanel()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.settings.backgroundColor())
  }

  @Builder
  ContentArea() {
    Column() {
      // 正文（章节名在顶部工具栏显示，正文区不再重复）
      if (this.pageIndex < this.pages.length) {
        Text(this.pages[this.pageIndex].content)
          .fontSize(this.settings.fontSize)
          .lineHeight(this.settings.fontSize * this.settings.lineHeight)
          .fontColor(this.settings.textColor())
          .letterSpacing(this.settings.letterSpacing)
          .textAlign(TextAlign.Start)
          .width('100%')
      }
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
        // 返回书架
        Image($r('app.media.ohos_ic_public_back'))
          .width(24)
          .height(24)
          .fillColor(this.settings.textColor())
          .onClick((): void => {
            router.back();
          })
        // 目录入口
        Image($r('app.media.ohos_ic_public_list'))
          .width(22)
          .height(22)
          .fillColor(this.settings.textColor())
          .margin({ left: 16 })
          .onClick((): void => { this.toggleToc(); })
        // 当前章节名（替代书名；正文区不再重复显示）
        Text(this.currentChapterTitle())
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

      // 4 图标工具栏（纯图标横排）：目录 / 听书 / 排版 / 设置
      Row() {
        Image($r('app.media.ohos_ic_public_list'))
          .width(26).height(26).fillColor(this.settings.textColor())
          .onClick((): void => { this.toggleToc(); })

        Image($r('app.media.ohos_ic_public_speaker'))
          .width(26).height(26).fillColor(this.ttsPlaying ? UiStyle.ACCENT : this.settings.textColor())
          .onClick((): void => { this.showTtsPanel = true; })

        Image($r('app.media.ohos_ic_public_typeset')).width(26).height(26).fillColor(this.settings.textColor())
          .onClick((): void => { this.showTypesetting = true; })

        Image($r('app.media.ohos_ic_public_settings')).width(26).height(26).fillColor(this.settings.textColor())
          .onClick((): void => { router.pushUrl({ url: 'pages/SettingsPage' }); })
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceEvenly)
      .padding({ top: 10, bottom: 16 })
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
  TtsPanel() {
    Column() {
      Column() {
        Row() {
          Text('听书').fontSize(18).fontWeight(FontWeight.Bold)
          Blank()
          Image($r('app.media.ohos_ic_public_close')).width(22).height(22)
            .onClick((): void => { this.showTtsPanel = false; })
        }.width('100%').padding({ left: 20, right: 20, top: 16, bottom: 10 })

        Text(`正在朗读 · ${this.currentChapterTitle()}`)
          .fontSize(13).fontColor(UiStyle.TEXT_SECONDARY)
          .width('100%').padding({ left: 20, right: 20, bottom: 12 })

        Row() {
          Button('◀◀ 上一章').fontSize(13).layoutWeight(1)
            .onClick((): void => { this.ttsJumpChapter(-1); })
          Button(this.ttsPlaying ? '❚❚ 暂停' : '▶ 播放').fontSize(13).layoutWeight(1)
            .margin({ left: 8, right: 8 })
            .onClick((): void => { this.toggleTts(); })
          Button('下一章 ▶▶').fontSize(13).layoutWeight(1)
            .onClick((): void => { this.ttsJumpChapter(1); })
        }.width('100%').padding({ left: 20, right: 20, top: 6, bottom: 12 })

        Column() {
          Row() {
            Text('语速').fontSize(15).width(60)
            Blank()
            Text(`${TtsService.getState().speed.toFixed(1)}x`).fontSize(13).fontColor(UiStyle.TEXT_SECONDARY)
          }.width('100%')
          Slider({ value: TtsService.getState().speed, min: 0.5, max: 2.0, step: 0.1 })
            .width('100%')
            .selectedColor(UiStyle.ACCENT)
            .onChange((value: number): void => { TtsService.setSpeed(value); })
        }.width('100%').padding({ left: 20, right: 20, top: 12 })

        Row() {
          Text('定时关闭').fontSize(15)
          Blank()
          Text(`${TtsService.getState().timerMinutes} 分钟`).fontSize(13).fontColor(UiStyle.TEXT_SECONDARY)
            .onClick((): void => {
              const next: number = TtsService.getState().timerMinutes >= 60 ? 0 : TtsService.getState().timerMinutes + 15;
              TtsService.setTimer(next);
            })
        }.width('100%').padding({ left: 20, right: 20, top: 14, bottom: 26 })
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
    .onClick((): void => { this.showTtsPanel = false; })
  }
}
