import router from '@ohos.router';
import promptAction from '@ohos.promptAction';
import { WebDavConfig, SyncResult, RemoteFileEntry } from '../model/WebDavConfig';
import { ReaderPreferences } from '../service/ReaderPreferences';
import { WebDavService } from '../service/WebDavService';
import { BackupService } from '../service/BackupService';
import { UiStyle } from '../common/UiStyle';

/**
 * WebDAV 备份页
 * - 完整备份：小说文件逐本上传/下载 + 进度、书签分离同步（推荐）
 * - 旧整包备份：单 JSON（历史兼容）
 */
@Entry
@Component
struct WebDavPage {
  @State config: WebDavConfig = new WebDavConfig();
  @State busy: boolean = false;
  @State statusText: string = '';
  @State detailText: string = '';
  @State showLegacy: boolean = false;
  @State showDownloadList: boolean = false;
  @State remoteFiles: RemoteFileEntry[] = [];
  @State selectedFiles: Set<string> = new Set<string>();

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
    this.detailText = '';
    promptAction.showToast({ message: this.statusText });
  }

  formatResult(r: SyncResult, isUpload: boolean): string {
    const chunk: string[] = [];
    if (isUpload) {
      chunk.push(`小说上传 ${r.uploadedFiles} 本`);
      chunk.push(`跳过(一致) ${r.skippedFiles} 本`);
    } else {
      chunk.push(`小说下载 ${r.downloadedFiles} 本`);
      chunk.push(`跳过(一致) ${r.skippedFiles} 本`);
    }
    chunk.push(`进度 ${r.progressUpdated} 本`);
    chunk.push(`书签 ${r.bookmarkUpdated} 条`);
    if (r.failed > 0) {
      chunk.push(`失败 ${r.failed}`);
    }
    return chunk.join(' · ');
  }

  async uploadLibrary(): Promise<void> {
    if (!this.config.isConfigured()) {
      promptAction.showToast({ message: '请先填写完整配置' });
      return;
    }
    this.busy = true;
    this.statusText = '正在上传书库…';
    this.detailText = '';
    await this.saveConfig();
    const r: SyncResult = await BackupService.uploadLibrary(this.config);
    this.busy = false;
    this.statusText = r.failed === 0 ? '上传完成' : '上传完成（部分失败）';
    this.detailText = this.formatResult(r, true);
    promptAction.showToast({ message: this.statusText });
  }

  /** 切换下载文件列表显示；首次打开时拉取远程文件清单 */
  async toggleDownloadList(): Promise<void> {
    if (this.showDownloadList) {
      this.showDownloadList = false;
      return;
    }
    if (!this.config.isConfigured()) {
      promptAction.showToast({ message: '请先填写完整配置' });
      return;
    }
    this.busy = true;
    await this.saveConfig();
    this.remoteFiles = await BackupService.listRemoteFiles(this.config);
    this.busy = false;
    this.statusText = '';
    this.detailText = '';
    this.showDownloadList = true;
    if (this.remoteFiles.length === 0) {
      this.statusText = '未发现远程文件（请先上传，或检查远程目录）';
    }
  }

  /** 全选 / 取消全选 */
  toggleSelectAll(): void {
    if (this.selectedFiles.size === this.remoteFiles.length && this.remoteFiles.length > 0) {
      this.selectedFiles = new Set<string>();
    } else {
      const all: Set<string> = new Set<string>();
      for (const f of this.remoteFiles) {
        all.add(f.name);
      }
      this.selectedFiles = all;
    }
  }

  /** 勾选 / 取消单个文件（重建 Set 以触发 UI 刷新） */
  toggleSelect(name: string): void {
    const next: Set<string> = new Set<string>(this.selectedFiles);
    if (next.has(name)) {
      next.delete(name);
    } else {
      next.add(name);
    }
    this.selectedFiles = next;
  }

  /** 下载勾选的文件 */
  async downloadSelected(): Promise<void> {
    if (this.selectedFiles.size === 0) {
      promptAction.showToast({ message: '请先勾选要下载的文件' });
      return;
    }
    const names: string[] = [];
    for (const name of this.selectedFiles) {
      names.push(name);
    }
    this.busy = true;
    this.statusText = '正在下载所选文件…';
    this.detailText = '';
    const r: SyncResult = await BackupService.downloadSelected(this.config, names);
    this.busy = false;
    this.statusText = r.failed === 0 ? '下载完成，请返回书架刷新' : '下载完成（部分失败）';
    this.detailText = this.formatResult(r, false);
    promptAction.showToast({ message: this.statusText });
  }

  /** 一键下载全部（保留入口，列表模式下也可直接用） */
  async downloadLibrary(): Promise<void> {
    if (!this.config.isConfigured()) {
      promptAction.showToast({ message: '请先填写完整配置' });
      return;
    }
    promptAction.showDialog({
      title: '确认下载',
      message: '将下载远程全部文件：一致的文件跳过，仅同步进度与书签；新增文件下载到本机书架。确定继续？',
      buttons: [
        { text: '取消', color: '#666666' },
        { text: '确认下载', color: UiStyle.PRIMARY.toString() }
      ]
    }, (err: Error, data: promptAction.ShowDialogSuccessResponse): void => {
      if (!err && data && data.index === 1) {
        this.doDownloadLibrary();
      }
    });
  }

  async doDownloadLibrary(): Promise<void> {
    this.busy = true;
    this.statusText = '正在下载书库…';
    this.detailText = '';
    const r: SyncResult = await BackupService.downloadLibrary(this.config);
    this.busy = false;
    this.statusText = r.failed === 0 ? '下载完成，请返回书架刷新' : '下载完成（部分失败）';
    this.detailText = this.formatResult(r, false);
    promptAction.showToast({ message: this.statusText });
  }

  // ----- 旧整包备份（历史兼容） -----
  async upload(): Promise<void> {
    if (!this.config.isConfigured()) {
      promptAction.showToast({ message: '请先填写完整配置' });
      return;
    }
    this.busy = true;
    await this.saveConfig();
    const ok: boolean = await BackupService.uploadBackup(this.config);
    this.busy = false;
    this.statusText = ok ? '整包备份上传成功' : '整包备份上传失败';
    this.detailText = '';
    promptAction.showToast({ message: this.statusText });
  }

  async restore(): Promise<void> {
    if (!this.config.isConfigured()) {
      promptAction.showToast({ message: '请先填写完整配置' });
      return;
    }
    promptAction.showDialog({
      title: '确认恢复',
      message: '整包恢复将覆盖本机书架、书签与排版设置，确定继续？',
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
    this.statusText = ok ? '整包恢复成功，请返回书架刷新' : '整包恢复失败，未找到备份或数据异常';
    this.detailText = '';
    promptAction.showToast({ message: this.statusText });
  }

  build() {
    Column() {
      // 标题栏
      Row() {
        Image($r('app.media.ohos_ic_public_back'))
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
          Text('备份走你自己的 WebDAV 服务，无需 App 账号。请使用应用专用密码。小说文件逐本存储，进度与书签单独同步；两端文件一致时只同步进度书签，不重复传输。')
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
          this.Field('账号', '用户名或邮箱', this.config.username, (v: string): void => {
            this.config.username = v;
          })
          this.Field('应用密码', 'WebDAV 应用专用密码', this.config.password, (v: string): void => {
            this.config.password = v;
          }, true)
          this.Field('远程目录', '/jianyue-backup', this.config.remoteDir, (v: string): void => {
            this.config.remoteDir = v;
          })

          // 测试连接
          Button('测试连接')
            .width('100%')
            .backgroundColor('#E8F0F8')
            .fontColor(UiStyle.PRIMARY)
            .margin({ top: 4 })
            .enabled(!this.busy)
            .onClick((): void => { this.testConnection(); })

          // ---- 完整备份 ----
          Text('完整备份（推荐）').fontSize(14).fontWeight(FontWeight.Medium)
            .fontColor(UiStyle.PRIMARY).width('100%').margin({ top: 24, bottom: 4 })
          Text('逐本上传小说文件，进度与书签单独存储；文件一致时自动跳过。')
            .fontSize(12).fontColor(UiStyle.TEXT_SECONDARY).width('100%').margin({ bottom: 10 })

          Button('完整上传书库')
            .width('100%')
            .backgroundColor(UiStyle.PRIMARY)
            .enabled(!this.busy)
            .onClick((): void => { this.uploadLibrary(); })

          Button(this.showDownloadList ? '收起文件列表' : '选择文件下载')
            .width('100%')
            .backgroundColor('#E8F0F8')
            .fontColor(UiStyle.PRIMARY)
            .margin({ top: 12 })
            .enabled(!this.busy)
            .onClick((): void => { this.toggleDownloadList(); })

          if (this.showDownloadList) {
            Column() {
              // 列表操作栏：全选 + 已选计数
              Row() {
                Text(`远程文件 ${this.remoteFiles.length} 个`)
                  .fontSize(13).fontColor(UiStyle.TEXT_SECONDARY)
                Blank()
                Text(`已选 ${this.selectedFiles.size}`)
                  .fontSize(13).fontColor(UiStyle.PRIMARY)
                  .margin({ right: 12 })
                Text(this.selectedFiles.size === this.remoteFiles.length && this.remoteFiles.length > 0 ? '取消全选' : '全选')
                  .fontSize(13).fontColor(UiStyle.PRIMARY)
                  .onClick((): void => { this.toggleSelectAll(); })
              }
              .width('100%')
              .padding({ left: 12, right: 12, top: 10, bottom: 10 })

              if (this.remoteFiles.length > 0) {
                List() {
                  ForEach(this.remoteFiles, (f: RemoteFileEntry): void => {
                    ListItem() {
                      Row() {
                        // 自绘勾选框：选中填主色并画勾，未选中为空心
                        Stack() {
                          if (this.selectedFiles.has(f.name)) {
                            Column() {
                              Row()
                                .width(10).height(6)
                                .border({ width: { bottom: 2, left: 2 }, color: Color.White })
                                .rotate({ angle: -45 })
                                .margin({ top: -2 })
                            }
                            .width(22).height(22)
                            .backgroundColor(UiStyle.PRIMARY)
                            .borderRadius(4)
                            .justifyContent(FlexAlign.Center)
                          } else {
                            Column()
                              .width(22).height(22)
                              .border({ width: 1.5, color: UiStyle.TEXT_SECONDARY })
                              .borderRadius(4)
                          }
                        }
                        .width(22).height(22)
                        Column() {
                          Text(f.name)
                            .fontSize(14).fontColor(UiStyle.TEXT_PRIMARY)
                            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                          Text(f.size >= 0 ? (f.size / 1024).toFixed(0) + ' KB' : '大小未知')
                            .fontSize(11).fontColor(UiStyle.TEXT_SECONDARY).margin({ top: 2 })
                        }
                        .layoutWeight(1)
                        .alignItems(HorizontalAlign.Start)
                        .margin({ left: 10 })
                      }
                      .width('100%')
                      .padding({ left: 12, right: 12, top: 8, bottom: 8 })
                      .onClick((): void => { this.toggleSelect(f.name); })
                    }
                  }, (f: RemoteFileEntry): string => f.name)
                }
                .width('100%')
                .height(240)
                .divider({ strokeWidth: 0.5, color: UiStyle.DIVIDER })

                Button(`下载选中 (${this.selectedFiles.size})`)
                  .width('100%')
                  .backgroundColor(UiStyle.PRIMARY)
                  .margin({ top: 12 })
                  .enabled(!this.busy && this.selectedFiles.size > 0)
                  .onClick((): void => { this.downloadSelected(); })

                Button('下载全部文件')
                  .width('100%')
                  .backgroundColor('#F4F6F8')
                  .fontColor(UiStyle.TEXT_PRIMARY)
                  .margin({ top: 8 })
                  .enabled(!this.busy)
                  .onClick((): void => { this.downloadLibrary(); })
              }
            }
            .width('100%')
            .backgroundColor(UiStyle.CARD_BG)
            .borderRadius(UiStyle.RADIUS)
            .margin({ top: 8 })
          }

          if (this.statusText.length > 0) {
            Text(this.statusText).fontSize(13).fontColor(UiStyle.PRIMARY).margin({ top: 16 })
          }
          if (this.detailText.length > 0) {
            Text(this.detailText).fontSize(12).fontColor(UiStyle.TEXT_SECONDARY).margin({ top: 6 })
          }
          if (this.busy) {
            LoadingProgress().width(32).height(32).margin({ top: 16 })
          }

          // ---- 旧整包备份（折叠兼容） ----
          Row() {
            Text('旧版整包备份（兼容旧数据）').fontSize(13).fontColor(UiStyle.TEXT_SECONDARY)
            Blank()
            Text(this.showLegacy ? '收起' : '展开')
              .fontSize(13).fontColor(UiStyle.PRIMARY)
          }
          .width('100%')
          .margin({ top: 26, bottom: 8 })
          .onClick((): void => { this.showLegacy = !this.showLegacy; })

          if (this.showLegacy) {
            Column() {
              Button('上传整包备份 (jianyue-backup.json)')
                .width('100%')
                .backgroundColor('#F4F6F8')
                .fontColor(UiStyle.TEXT_PRIMARY)
                .enabled(!this.busy)
                .onClick((): void => { this.upload(); })
              Button('从整包恢复（覆盖）')
                .width('100%')
                .backgroundColor('#FDEDEC')
                .fontColor(UiStyle.DANGER)
                .margin({ top: 12 })
                .enabled(!this.busy)
                .onClick((): void => { this.restore(); })
            }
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
