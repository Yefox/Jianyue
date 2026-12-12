/**
 * 排版设置模型（差异化重点：精细排版）
 */
export enum ReaderTheme {
  LIGHT = 'light',   // 米白纸感（默认，#F6F1E7）
  SEPIA = 'sepia',   // 暖黄羊皮（#EFE4CC）
  GRAY = 'gray',     // 浅灰雾面（#EAECEF）
  GREEN = 'green',   // 淡绿护眼（#E3EDCD）
  OLED = 'oled',     // 淡蓝护眼（#E4EEF6）
  DARK = 'dark'      // 暗灰夜间（#1E2022）
}

export enum PageTurnMode {
  HORIZONTAL = 'horizontal', // 左右翻页
  VERTICAL = 'vertical'      // 上下滚动
}

export class ReaderSettings {
  /** 字号（px） */
  fontSize: number = 20;
  /** 行距倍数 */
  lineHeight: number = 1.7;
  /** 段间距（px） */
  paragraphGap: number = 12;
  /** 首行缩进（px） */
  firstLineIndent: number = 40;
  /** 水平页边距（px） */
  marginHorizontal: number = 24;
  /** 垂直页边距（px） */
  marginVertical: number = 20;
  /** 字间距（px） */
  letterSpacing: number = 0;
  /** 字体名（'default' 或用户导入字体名） */
  fontName: string = 'default';
  /** 主题 */
  theme: ReaderTheme = ReaderTheme.LIGHT;
  /** 翻页模式 */
  pageTurnMode: PageTurnMode = PageTurnMode.HORIZONTAL;
  /** 亮度百分比（1~100，100 为系统亮度） */
  brightness: number = 100;

  /** 背景色（六套主题） */
  backgroundColor(): string {
    switch (this.theme) {
      case ReaderTheme.SEPIA:
        return '#EFE4CC'; // 暖黄羊皮
      case ReaderTheme.GRAY:
        return '#EAECEF'; // 浅灰雾面
      case ReaderTheme.GREEN:
        return '#E3EDCD'; // 淡绿护眼
      case ReaderTheme.OLED:
        return '#E4EEF6'; // 淡蓝护眼
      case ReaderTheme.DARK:
        return '#1E2022'; // 暗灰夜间
      case ReaderTheme.LIGHT:
      default:
        return '#F6F1E7'; // 米白纸感
    }
  }

  /** 正文色（六套主题） */
  textColor(): string {
    switch (this.theme) {
      case ReaderTheme.SEPIA:
        return '#3A3126'; // 暖黄羊皮
      case ReaderTheme.GRAY:
        return '#26292E'; // 浅灰雾面
      case ReaderTheme.GREEN:
        return '#263326'; // 淡绿护眼
      case ReaderTheme.OLED:
        return '#25313B'; // 淡蓝护眼
      case ReaderTheme.DARK:
        return '#B0B5BA'; // 暗灰夜间
      case ReaderTheme.LIGHT:
      default:
        return '#2B2B2B'; // 米白纸感
    }
  }

  static default(): ReaderSettings {
    return new ReaderSettings();
  }

  /**
   * 从持久化 JSON 恢复为真正的类实例。
   * 注意：JSON.parse() 只会得到纯数据对象，不含原型链上的 backgroundColor()/textColor()，
   * 直接把它当作 ReaderSettings 使用会在 build() 渲染时抛 "undefined is not callable"。
   * 这里逐字段拷贝回一个新实例，确保方法可用，并对损坏数据做兜底。
   */
  static fromJson(json: string): ReaderSettings {
    const result: ReaderSettings = new ReaderSettings();
    if (json.length === 0) {
      return result;
    }
    try {
      const raw: ReaderSettings = JSON.parse(json) as ReaderSettings;
      if (typeof raw.fontSize === 'number') { result.fontSize = raw.fontSize; }
      if (typeof raw.lineHeight === 'number') { result.lineHeight = raw.lineHeight; }
      if (typeof raw.paragraphGap === 'number') { result.paragraphGap = raw.paragraphGap; }
      if (typeof raw.firstLineIndent === 'number') { result.firstLineIndent = raw.firstLineIndent; }
      if (typeof raw.marginHorizontal === 'number') { result.marginHorizontal = raw.marginHorizontal; }
      // 垂直边距上限收紧到 20，避免旧存档的大边距继续生效
      if (typeof raw.marginVertical === 'number') {
        result.marginVertical = Math.min(raw.marginVertical, 20);
      }
      if (typeof raw.letterSpacing === 'number') { result.letterSpacing = raw.letterSpacing; }
      if (typeof raw.brightness === 'number') { result.brightness = raw.brightness; }
      if (typeof raw.fontName === 'string') { result.fontName = raw.fontName; }
      if (raw.theme === ReaderTheme.LIGHT || raw.theme === ReaderTheme.SEPIA ||
          raw.theme === ReaderTheme.GRAY || raw.theme === ReaderTheme.GREEN ||
          raw.theme === ReaderTheme.OLED || raw.theme === ReaderTheme.DARK) {
        result.theme = raw.theme;
      }
      if (raw.pageTurnMode === PageTurnMode.HORIZONTAL || raw.pageTurnMode === PageTurnMode.VERTICAL) {
        result.pageTurnMode = raw.pageTurnMode;
      }
    } catch (err) {
      // 数据损坏时保留默认值，不允许异常冒泡
    }
    return result;
  }
}
