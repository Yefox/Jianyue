/**
 * 排版设置模型（差异化重点：精细排版）
 */
export enum ReaderTheme {
  LIGHT = 'light',
  SEPIA = 'sepia',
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

  /** 背景色（按主题返回） */
  backgroundColor(): string {
    switch (this.theme) {
      case ReaderTheme.SEPIA:
        return '#F5EADB';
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
      case ReaderTheme.LIGHT:
      default:
        return '#222222';
    }
  }

  static default(): ReaderSettings {
    return new ReaderSettings();
  }
}
