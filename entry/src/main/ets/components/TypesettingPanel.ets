import { ReaderSettings, ReaderTheme, PageTurnMode } from '../model/ReaderSettings';
import { UiStyle } from '../common/UiStyle';

/**
 * 排版设置面板（差异化重点）
 * 字号、行距、段距、页边距、主题、翻页模式，实时预览
 */
@Component
export struct TypesettingPanel {
  @Prop settings: ReaderSettings;
  onSettingsChanged: (settings: ReaderSettings) => void = (): void => {};
  onClose: () => void = (): void => {};

  /** 修改设置：复制当前值 -> 应用变更 -> 回传，触发实时重排 */
  private update(mutator: (s: ReaderSettings) => void): void {
    const copy: ReaderSettings = ReaderSettings.default();
    copy.fontSize = this.settings.fontSize;
    copy.lineHeight = this.settings.lineHeight;
    copy.paragraphGap = this.settings.paragraphGap;
    copy.firstLineIndent = this.settings.firstLineIndent;
    copy.marginHorizontal = this.settings.marginHorizontal;
    copy.marginVertical = this.settings.marginVertical;
    copy.letterSpacing = this.settings.letterSpacing;
    copy.fontName = this.settings.fontName;
    copy.theme = this.settings.theme;
    copy.pageTurnMode = this.settings.pageTurnMode;
    copy.brightness = this.settings.brightness;
    mutator(copy);
    this.onSettingsChanged(copy);
  }

  build() {
    Column() {
      // 标题栏
      Row() {
        Text('排版设置')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
        Blank()
        Image($r('app.media.ohos_ic_public_close'))
          .width(22)
          .height(22)
          .onClick((): void => { this.onClose(); })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 16, bottom: 12 })

      Scroll() {
        Column() {
          // 亮度（参考阅读器：100 为系统亮度，调低叠加遮罩变暗）
          Column() {
            Row() {
              Text('亮度').fontSize(15).width(80)
              Blank()
              Text(`${this.settings.brightness}%`).fontSize(13).fontColor(UiStyle.TEXT_SECONDARY)
            }.width('100%')
            Slider({ value: this.settings.brightness, min: 20, max: 100, step: 1 })
              .width('100%')
              .onChange((value: number): void => {
                this.update((s: ReaderSettings): void => { s.brightness = value; });
              })
          }.width('100%').padding({ top: 10, bottom: 6 })

          // 预设主题卡片（六套：米白纸感/暖黄羊皮/浅灰雾面/淡绿护眼/OLED夜间/暗灰夜间）
          Column() {
            Text('主题预设').fontSize(14).fontColor(UiStyle.TEXT_SECONDARY).width('100%')
            Row() {
              this.PresetCard('米白', ReaderTheme.LIGHT)
              this.PresetCard('羊皮', ReaderTheme.SEPIA)
              this.PresetCard('浅灰', ReaderTheme.GRAY)
              this.PresetCard('淡绿', ReaderTheme.GREEN)
              this.PresetCard('OLED', ReaderTheme.OLED)
              this.PresetCard('暗灰', ReaderTheme.DARK)
            }
            .width('100%')
            .justifyContent(FlexAlign.SpaceBetween)
            .margin({ top: 10 })
          }.width('100%').padding({ top: 10, bottom: 6 })

          // 主题色圆点（六套主题快速切换）
          Column() {
            Text('主题色').fontSize(14).fontColor(UiStyle.TEXT_SECONDARY).width('100%')
            Row() {
              this.ColorDot(ReaderTheme.LIGHT)
              this.ColorDot(ReaderTheme.SEPIA)
              this.ColorDot(ReaderTheme.GRAY)
              this.ColorDot(ReaderTheme.GREEN)
              this.ColorDot(ReaderTheme.OLED)
              this.ColorDot(ReaderTheme.DARK)
            }
            .width('100%')
            .justifyContent(FlexAlign.SpaceEvenly)
            .margin({ top: 12 })
          }.width('100%').padding({ top: 10, bottom: 6 })

          // 字号
          Column() {
            Row() {
              Text('字号').fontSize(15).width(80)
              Blank()
              Text(`${this.settings.fontSize} px`).fontSize(13).fontColor(UiStyle.TEXT_SECONDARY)
            }.width('100%')
            Slider({ value: this.settings.fontSize, min: 14, max: 32, step: 1 })
              .width('100%')
              .onChange((value: number): void => {
                this.update((s: ReaderSettings): void => { s.fontSize = value; });
              })
          }.width('100%').padding({ top: 10, bottom: 6 })

          // 行距
          Column() {
            Row() {
              Text('行距').fontSize(15).width(80)
              Blank()
              Text(`${this.settings.lineHeight.toFixed(1)} 倍`).fontSize(13).fontColor(UiStyle.TEXT_SECONDARY)
            }.width('100%')
            Slider({ value: this.settings.lineHeight, min: 1.0, max: 2.4, step: 0.1 })
              .width('100%')
              .onChange((value: number): void => {
                this.update((s: ReaderSettings): void => { s.lineHeight = value; });
              })
          }.width('100%').padding({ top: 10, bottom: 6 })

          // 段间距
          Column() {
            Row() {
              Text('段间距').fontSize(15).width(80)
              Blank()
              Text(`${this.settings.paragraphGap} px`).fontSize(13).fontColor(UiStyle.TEXT_SECONDARY)
            }.width('100%')
            Slider({ value: this.settings.paragraphGap, min: 0, max: 30, step: 2 })
              .width('100%')
              .onChange((value: number): void => {
                this.update((s: ReaderSettings): void => { s.paragraphGap = value; });
              })
          }.width('100%').padding({ top: 10, bottom: 6 })

          // 水平页边距
          Column() {
            Row() {
              Text('页边距').fontSize(15).width(80)
              Blank()
              Text(`${this.settings.marginHorizontal} px`).fontSize(13).fontColor(UiStyle.TEXT_SECONDARY)
            }.width('100%')
            Slider({ value: this.settings.marginHorizontal, min: 8, max: 48, step: 2 })
              .width('100%')
              .onChange((value: number): void => {
                this.update((s: ReaderSettings): void => { s.marginHorizontal = value; });
              })
          }.width('100%').padding({ top: 10, bottom: 6 })

          // 翻页模式
          Row() {
            Text('翻页').fontSize(15).width(80)
            Blank()
            Button('左右')
              .fontSize(13)
              .backgroundColor(this.settings.pageTurnMode === PageTurnMode.HORIZONTAL ? UiStyle.PRIMARY : '#E8E8E8')
              .fontColor(this.settings.pageTurnMode === PageTurnMode.HORIZONTAL ? Color.White : '#333333')
              .onClick((): void => { this.update((s: ReaderSettings): void => { s.pageTurnMode = PageTurnMode.HORIZONTAL; }); })
            Button('上下')
              .fontSize(13)
              .backgroundColor(this.settings.pageTurnMode === PageTurnMode.VERTICAL ? UiStyle.PRIMARY : '#E8E8E8')
              .fontColor(this.settings.pageTurnMode === PageTurnMode.VERTICAL ? Color.White : '#333333')
              .margin({ left: 6 })
              .onClick((): void => { this.update((s: ReaderSettings): void => { s.pageTurnMode = PageTurnMode.VERTICAL; }); })
          }.width('100%').padding({ top: 10, bottom: 10 })

          // 字体（P1 接入导入）
          Row() {
            Text('字体').fontSize(15).width(80)
            Blank()
            Text(this.settings.fontName === 'default' ? '系统默认' : this.settings.fontName)
              .fontSize(13).fontColor(UiStyle.TEXT_SECONDARY)
          }.width('100%').padding({ top: 10, bottom: 10 })

          // 一键重置
          Button('恢复默认')
            .width('100%')
            .margin({ top: 16, bottom: 24 })
            .backgroundColor('#F0F0F0')
            .fontColor('#333333')
            .onClick((): void => { this.onSettingsChanged(ReaderSettings.default()); })
        }
        .width('100%')
        .padding({ left: 20, right: 20 })
      }
      .width('100%')
      .layoutWeight(1)
    }
    .width('100%')
    .height('68%')
    .backgroundColor(Color.White)
    .borderRadius({ topLeft: 20, topRight: 20 })
    .padding({ bottom: 16 })
  }

  /** 取主题背景色（用于预设卡 preview 与主题色圆点） */
  private themeBg(theme: ReaderTheme): string {
    const s: ReaderSettings = ReaderSettings.default();
    s.theme = theme;
    return s.backgroundColor();
  }

  /** 主题预设卡片 */
  @Builder
  PresetCard(name: string, theme: ReaderTheme) {
    Column() {
      Row()
        .width('100%')
        .height(44)
        .backgroundColor(this.themeBg(theme))
        .borderRadius(6)
        .border({ width: this.settings.theme === theme ? 2 : 1,
          color: this.settings.theme === theme ? UiStyle.PRIMARY : '#E0E0E0' })
      Text(name)
        .fontSize(12)
        .fontColor(this.settings.theme === theme ? UiStyle.PRIMARY : UiStyle.TEXT_SECONDARY)
        .margin({ top: 6 })
    }
    .width('15%')
    .onClick((): void => { this.update((s: ReaderSettings): void => { s.theme = theme; }); })
  }

  /** 主题色圆点 */
  @Builder
  ColorDot(theme: ReaderTheme) {
    Column() {
      Row()
        .width(30)
        .height(30)
        .backgroundColor(this.themeBg(theme))
        .borderRadius(15)
        .border({ width: 1, color: '#C8C8C8' })
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
      if (this.settings.theme === theme) {
        Row()
          .width(10)
          .height(10)
          .borderRadius(5)
          .backgroundColor(UiStyle.PRIMARY)
      }
    }
    .onClick((): void => { this.update((s: ReaderSettings): void => { s.theme = theme; }); })
  }
}
