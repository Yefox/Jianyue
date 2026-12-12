/**
 * 排版设置模型（差异化重点：精细排版）
 */
export enum ReaderTheme {
  LIGHT = 'light',
  GRAY = 'gray',
  SEPIA = 'sepia',
  GREEN = 'green',
  BLUE = 'blue',
  DARK = 'dark'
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
  marginVertical: number = 32;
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

  /** 背景色（按主题返回，参考阅读器多套配色） */
  backgroundColor(): string {
    switch (this.theme) {
      case ReaderTheme.GRAY:
        return '#E8EAED';
      case ReaderTheme.SEPIA:
        return '#F5EADB';
      case ReaderTheme.GREEN:
        return '#E3EDE0';
      case ReaderTheme.BLUE:
        return '#DBE7F0';
      case ReaderTheme.DARK:
        return '#1C1C1E';
      case ReaderTheme.LIGHT:
      default:
        return '#FAF8F3';
    }
  }

  /** 正文色（按主题返回） */
  textColor(): string {
    switch (this.theme) {
      case ReaderTheme.DARK:
        return '#D8D8D8';
      case ReaderTheme.SEPIA:
        return '#4A3B2A';
      case ReaderTheme.BLUE:
        return '#1E3242';
      case ReaderTheme.GREEN:
        return '#27382A';
      case ReaderTheme.GRAY:
        return '#2A2A2A';
      case ReaderTheme.LIGHT:
      default:
        return '#222222';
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
      if (typeof raw.marginVertical === 'number') { result.marginVertical = raw.marginVertical; }
      if (typeof raw.letterSpacing === 'number') { result.letterSpacing = raw.letterSpacing; }
      if (typeof raw.brightness === 'number') { result.brightness = raw.brightness; }
      if (typeof raw.fontName === 'string') { result.fontName = raw.fontName; }
      if (raw.theme === ReaderTheme.LIGHT || raw.theme === ReaderTheme.GRAY ||
          raw.theme === ReaderTheme.SEPIA || raw.theme === ReaderTheme.GREEN ||
          raw.theme === ReaderTheme.BLUE || raw.theme === ReaderTheme.DARK) {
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
