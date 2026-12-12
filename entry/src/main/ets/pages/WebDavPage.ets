import router from '@ohos.router';
import promptAction from '@ohos.promptAction';
import { WebDavConfig } from '../model/WebDavConfig';
import { ReaderPreferences } from '../service/ReaderPreferences';
import { WebDavService } from '../service/WebDavService';
import { BackupService } from '../service/BackupService';
import { UiStyle } from '../common/UiStyle';

/**
 * WebDAV 备份页（首期唯一的备份方案）
 * 配置服务器地址/账号/应用密码/远程目录；上传备份、下载恢复
 */
@Entry
@Component
struct WebDavPage {
  @State config: WebDavConfig = new WebDavConfig();
  @State busy: boolean = false;
  @State statusText: string = '';

  async aboutToAppear(): Promise<void> {
    this.config = await ReaderPreferences.getWebDavConfig();
  }

  async saveConfig(): Promise<void> {
    await ReaderPreferences.saveWebDavConfig(this.config);
    promptAction.showToast({ message: '配置已保存' });
  }

  async testConnection(): Promise<void> {
    if (!this.config.isConfigured()) {
      promptAction.showToast({ message: '请先填写完整配置' });
      return;
    }
    this.busy = true;
    const ok: boolean = await WebDavService.testConnection(this.config);
    this.busy = false;
    this.statusText = ok ? '连接成功' : '连接失败，请检查地址与凭据';
    promptAction.showToast({ message: this.statusText });
  }

  async upload(): Promise<void> {
    if (!this.config.isConfigured()) {
      promptAction.showToast({ message: '请先填写完整配置' });
      return;
    }
    this.busy = true;
    await this.saveConfig();
    const ok: boolean = await BackupService.uploadBackup(this.config);
    this.busy = false;
    this.statusText = ok ? '备份上传成功' : '备份上传失败';
    promptAction.showToast({ message: this.statusText });
  }

  async restore(): Promise<void> {
    if (!this.config.isConfigured()) {
      promptAction.showToast({ message: '请先填写完整配置' });
      return;
    }
    // 覆盖确认
    promptAction.showDialog({
      title: '确认恢复',
      message: '下载恢复将覆盖本机书架、书签与排版设置，确定继续？',
      buttons: [
        { text: '取消', color: '#666666' },
        { text: '确认覆盖', color: UiStyle.DANGER.toString() }
      ]
    }, (err: Error, data: promptAction.ShowDialogSuccessResponse): void => {
      if (!err && data && data.index === 1) {
        this.doRestore();
      }
    });
  }

  async doRestore(): Promise<void> {
    this.busy = true;
    const ok: boolean = await BackupService.restoreBackup(this.config, true);
    this.busy = false;
    this.statusText = ok ? '恢复成功，请返回书架刷新' : '恢复失败，未找到备份或数据异常';
    promptAction.showToast({ message: this.statusText });
  }

  build() {
    Column() {
      // 标题栏
      Row() {
        Image($r('sys.media.ohos_ic_public_back'))
          .width(24).height(24)
          .fillColor(UiStyle.PRIMARY)
          .onClick((): void => { router.back(); })
        Text('WebDAV 备份')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(UiStyle.PRIMARY)
          .margin({ left: 12 })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 16 })

      Scroll() {
        Column() {
          // 说明
          Text('备份走你自己的 WebDAV 服务，无需 App 账号。请确保使用应用专用密码。')
            .fontSize(13)
            .fontColor(UiStyle.TEXT_SECONDARY)
            .width('100%')
            .padding(12)
            .backgroundColor('#EEF3F8')
            .borderRadius(8)
            .margin({ bottom: 16 })

          // 服务器地址
          this.Field('服务器地址', 'https://dav.example.com/dav/', this.config.serverUrl, (v: string): void => {
            this.config.serverUrl = v;
          })
          // 账号
          this.Field('账号', '用户名或邮箱', this.config.username, (v: string): void => {
            this.config.username = v;
          })
          // 应用密码
          this.Field('应用密码', 'WebDAV 应用专用密码', this.config.password, (v: string): void => {
            this.config.password = v;
          }, true)
          // 远程目录
          this.Field('远程目录', '/jianyue-backup', this.config.remoteDir, (v: string): void => {
            this.config.remoteDir = v;
          })

          // 测试连接
          Button('测试连接')
            .width('100%')
            .backgroundColor('#E8F0F8')
            .fontColor(UiStyle.PRIMARY)
            .margin({ top: 8 })
            .enabled(!this.busy)
            .onClick((): void => { this.testConnection(); })

          // 上传备份
          Button('上传备份')
            .width('100%')
            .backgroundColor(UiStyle.PRIMARY)
            .margin({ top: 20 })
            .enabled(!this.busy)
            .onClick((): void => { this.upload(); })

          // 下载恢复
          Button('下载恢复到本机')
            .width('100%')
            .backgroundColor('#FDEDEC')
            .fontColor(UiStyle.DANGER)
            .margin({ top: 12 })
            .enabled(!this.busy)
            .onClick((): void => { this.restore(); })

          if (this.statusText.length > 0) {
            Text(this.statusText)
              .fontSize(13)
              .fontColor(UiStyle.TEXT_SECONDARY)
              .margin({ top: 16 })
          }

          if (this.busy) {
            LoadingProgress().width(32).height(32).margin({ top: 16 })
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16 })
      }
      .width('100%')
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(UiStyle.PAGE_BG)
  }

  @Builder
  Field(label: string, placeholder: string, value: string, onChange: (v: string) => void, isPassword: boolean = false) {
    Column() {
      Text(label).fontSize(13).fontColor(UiStyle.TEXT_SECONDARY).margin({ bottom: 6 }).width('100%')
      TextInput({ placeholder: placeholder, text: value })
        .width('100%')
        .height(44)
        .type(isPassword ? InputType.Password : InputType.Normal)
        .backgroundColor(Color.White)
        .borderRadius(8)
        .padding({ left: 12, right: 12 })
        .onChange((v: string): void => { onChange(v); })
    }
    .width('100%')
    .margin({ bottom: 14 })
  }
}
