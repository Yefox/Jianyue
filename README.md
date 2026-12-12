# 简阅 JianYue · HarmonyOS 原生阅读器

以文石 BOOX 阅读器为功能参考蓝本、面向 **HarmonyOS 7 原生（ArkTS + ArkUI）** 重新规划的阅读器。本地优先、无账号、隐私友好。

> 当前状态：**P0 工程骨架 + 核心模块**。代码在 Windows 环境生成，本机未安装 DevEco Studio，因此**尚未真机编译验证**。请用 DevEco Studio 导入后完成编译/运行验证。

---

## 功能范围（已按需求收敛）

### 保留
- **书架管理**：导入、搜索、排序、置顶、删除、阅读进度
- **阅读核心**：EPUB / TXT 解析与自研轻量排版
- **精细排版**：字号、行距、段距、页边距、主题（明亮/护眼/夜间）、翻页模式
- **书签**：添加/删除/列表/跳转原文（笔记类只保留书签）
- **听书**：TTS 服务骨架（P1 落地真机合成、后台续播、锁屏控件）
- **WebDAV 备份**：上传备份 / 下载恢复（首期唯一备份方案）

### 明确不做
- 手写 / 图层 / 电磁笔
- 文字批注、高亮、下划线、摘录、笔记簿
- **PDF 格式与渲染**
- 分享、导出 PDF、OPDS 在线书库
- 账号与会员体系（无登录）
- 多网盘：OneDrive、189 天翼云盘**暂缓**（待接口确认后评估）

---

## 目录结构

```
jianyue/
├── build-profile.json5              # 工程构建配置（API 12 / HarmonyOS）
├── oh-package.json5                 # 工程依赖
├── hvigorfile.ts                    # 工程构建脚本
├── entry/
│   ├── src/main/
│   │   ├── module.json5             # 模块配置：权限、Ability、扩展
│   │   ├── resources/               # 字符串/颜色/图标（中英双语）
│   │   └── ets/
│   │       ├── app.ets              # App 入口
│   │       ├── entryability/
│   │       │   ├── EntryAbility.ets         # 主入口，初始化偏好
│   │       │   └── TtsPlaybackExtension.ets # 听书后台服务（骨架）
│   │       ├── model/               # 数据模型
│   │       │   ├── Book.ets
│   │       │   ├── Bookmark.ets
│   │       │   ├── ReadingContent.ets
│   │       │   ├── ReaderSettings.ets
│   │       │   └── WebDavConfig.ets
│   │       ├── service/             # 核心服务
│   │       │   ├── ReaderPreferences.ets    # 本地持久化
│   │       │   ├── BookParser.ets           # 解析分派
│   │       │   ├── TxtParser.ets            # TXT 解析 + 切章
│   │       │   ├── EpubParser.ets           # EPUB 解析（骨架）
│   │       │   ├── LayoutEngine.ets         # 排版分页引擎
│   │       │   ├── WebDavService.ets        # WebDAV PROPFIND/GET/PUT
│   │       │   ├── BackupService.ets        # 备份/恢复编排
│   │       │   └── TtsService.ets           # 听书服务（骨架）
│   │       ├── components/
│   │       │   └── TypesettingPanel.ets     # 排版面板
│   │       ├── common/UiStyle.ets           # 全局样式
│   │       └── pages/
│   │           ├── ShelfPage.ets            # 书架首页（三 Tab）
│   │           ├── ReaderPage.ets           # 阅读页（核心）
│   │           ├── BookmarkPage.ets         # 书签
│   │           ├── SettingsPage.ets         # 设置
│   │           ├── WebDavPage.ets           # WebDAV 备份
│   │           └── ImportPage.ets           # 导入中心
│   └── src/ohosTest/ets/test/
│       └── LayoutEngine.test.ets    # 排版/解析单元测试
```

---

## 构建与运行

1. 安装 **DevEco Studio**（建议 4.x，API 12）。
2. `File > Open` 选择本仓库根目录。
3. 等待 hvigor 同步依赖，确认无红字报错。
4. 连接真机或启动模拟器，`Run > Run 'entry'`。
5. 单元测试：右键 `LayoutEngine.test.ets` → Run。

> 若编译报错，多为 API 版本差异（如 `textToSpeech`、`DocumentViewPicker`、`@ohos.util.TextDecoder`），
> 请按你本地 SDK 的实际接口微调 —— 这些点已在代码注释中标注。

---

## 已知待办（按优先级）

### P0 需真机验证
- [ ] 文件选择器导入 URI 的持久化与再次读取权限（需申请临时授权持久化）
- [ ] `window.getLastWindow` / 视口尺寸获取在真机上的准确性
- [ ] WebDAV 与各服务的兼容性（PROPFIND 支持不一致时的降级）

### P1
- [ ] EPUB 完整 ZIP 解析（当前骨架读取"已解压目录"，需移植轻量 zip 库）
- [ ] TTS 真机合成、后台续播、锁屏控件、定时关闭
- [ ] 系统文件选择器中文编码识别（GBK/GB18030）
- [ ] 字体导入、补充字体链
- [ ] 阅读统计、词典/翻译接入
- [ ] OneDrive / 189 天翼云盘（待接口确认）

---

## 说明

- 数据全部存本机（`@ohos.data.preferences`），无账号、无云端依赖（除用户自配的 WebDAV）。
- 文件访问用系统选择器，不申请"所有文件访问"权限。
- 颜色主色 `#1F4E79`（深蓝专业色系）。
- 规划文档见项目外的 `jianyue-plan.html`。

MIT License.
