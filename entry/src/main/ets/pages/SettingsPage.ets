import router from '@ohos.router';
import { UiStyle } from '../common/UiStyle';

/**
 * 设置页（无账号、无会员）
 * 只包含：WebDAV 备份、字体管理入口、语言、关于、反馈
 */
@Entry
@Component
export struct SettingsPage {
  build() {
    Column() {
      Text('设置')
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .fontColor(UiStyle.PRIMARY)
        .width('100%')
        .padding({ left: 16, top: 16, bottom: 12 })

      List() {
        ListItem() {
          this.SettingItem('WebDAV 备份', '上传备份 / 下载恢复', (): void => {
            router.pushUrl({ url: 'pages/WebDavPage' });
          })
        }
        ListItem() {
          this.SettingItem('字体管理', '系统字体 / 导入字体（P1）', (): void => {
            // P1: 字体导入页
          })
        }
        ListItem() {
          this.SettingItem('语言', '跟随系统', (): void => {})
        }
        ListItem() {
          this.SettingItem('意见反馈', '', (): void => {})
        }
        ListItem() {
          this.SettingItem('关于', '简阅 JianYue · HarmonyOS 原生版 v0.1', (): void => {})
        }
      }
      .width('100%')
      .layoutWeight(1)
      .padding({ left: 16, right: 16 })

      Text('本地优先 · 无账号 · 数据存于本机')
        .fontSize(12)
        .fontColor(UiStyle.TEXT_SECONDARY)
        .margin({ bottom: 24 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(UiStyle.PAGE_BG)
  }

  @Builder
  SettingItem(title: string, subtitle: string, onClick: () => void) {
    Row() {
      Column() {
        Text(title).fontSize(16)
        if (subtitle.length > 0) {
          Text(subtitle).fontSize(12).fontColor(UiStyle.TEXT_SECONDARY).margin({ top: 4 })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      Image($r('app.media.ohos_ic_public_arrow_right'))
        .width(18)
        .height(18)
        .fillColor(UiStyle.TEXT_SECONDARY)
    }
    .width('100%')
    .padding({ top: 16, bottom: 16, left: 16, right: 16 })
    .backgroundColor(UiStyle.CARD_BG)
    .borderRadius(UiStyle.RADIUS)
    .margin({ bottom: 10 })
    .onClick(onClick)
  }
}
