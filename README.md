<div align="center">
  <img width="160" height="160" src="assets/images/logo/logo.png" alt="PiliNara logo" />
  <h1>PiliNara 鸿蒙版 (HarmonyOS / OpenHarmony)</h1>
  <p>基于 Flutter 开发的第三方哔哩哔哩客户端 <strong>PiliNara</strong> 的 HarmonyOS / OpenHarmony 移植版</p>

  <p>
    <strong>简体中文</strong> | <a href="README.en.md">English</a>
  </p>

  <p>
    <a href="https://github.com/dev4harmony/PiliNara/releases"><img src="https://img.shields.io/github/v/release/dev4harmony/PiliNara?include_prereleases" alt="GitHub Release" /></a>
    <a href="https://github.com/dev4harmony/PiliNara/stargazers"><img src="https://img.shields.io/github/stars/dev4harmony/PiliNara" alt="GitHub Stars" /></a>
    <a href="https://github.com/dev4harmony/PiliNara/releases"><img src="https://img.shields.io/github/downloads/dev4harmony/PiliNara/total" alt="GitHub Downloads" /></a>
    <a href="LICENSE"><img src="https://img.shields.io/github/license/dev4harmony/PiliNara" alt="License" /></a>
  </p>

  <p>由 <a href="https://github.com/orgs/dev4harmony/teams/flutter-dev">dev4harmony/flutter-dev</a> 维护 · QQ 交流群：<strong>1106472996</strong></p>
</div>

## 项目定位与上游关系

本仓库（`dev4harmony/PiliNara`）将 [Starfallan/PiliNara](https://github.com/Starfallan/PiliNara) 的产品代码与 [dev4harmony/PiliPlus](https://github.com/dev4harmony/PiliPlus) 的鸿蒙平台适配层结合，提供适用于 HarmonyOS / OpenHarmony 的 PiliNara 客户端。

| 项目 | 角色 / 关系 |
| --- | --- |
| [dev4harmony/PiliNara](https://github.com/dev4harmony/PiliNara)（本仓库 `ohos` 分支） | **PiliNara 鸿蒙移植版**；包名 `com.dev4harmony.pilinara`，可与 PiliPlus 鸿蒙版共存 |
| [Starfallan/PiliNara](https://github.com/Starfallan/PiliNara) | **产品上游**：提供应用功能、界面设计与 PiliNara 独有增强特性 |
| [dev4harmony/PiliPlus](https://github.com/dev4harmony/PiliPlus)（`ohos` 分支） | **鸿蒙适配来源**：提供 HarmonyOS 平台桥接与原生能力适配参考 |

> [!IMPORTANT]
> 本分支只专注于**将 PiliNara 适配到 HarmonyOS** 并定期同步上游更新：
>
> - 产品功能、交互行为与界面设计均以 [Starfallan/PiliNara](https://github.com/Starfallan/PiliNara) 为准，鸿蒙侧一般不新增非平台相关的产品功能。
> - 如需 **Android / iOS / Windows / Linux / macOS** 版本，请前往上游仓库 [Starfallan/PiliNara](https://github.com/Starfallan/PiliNara)。

## 特性概览

### 鸿蒙平台适配

- **多设备形态支持**：适配 HarmonyOS 手机、平板、折叠屏与 2in1 设备（`phone` / `tablet` / `2in1`），针对折叠状态、屏幕方向与挖孔安全区做了专门处理。
- **独立共存与应用分身**：独立包名 `com.dev4harmony.pilinara`，可与 PiliPlus 鸿蒙版共存，支持应用分身（最多 5 个实例）。
- **原生系统能力**：支持系统画中画、跨设备接续、后台音频播放与离线缓存、以及 `bilibili://` / `bilibili.com` / `b23.tv` 深度链接唤起。
- **硬件合成优化**：配套 Flutter 引擎渲染补丁，使视频与网页平台视图尽可能走 RenderService 硬件合成（原理见 [tool/patches/README.md](tool/patches/README.md)）。
- **配置互通**：支持导入 PiliPlus 的设置与数据，并支持导出设置与数据回 PiliPlus。

### 继承自 PiliNara 上游的核心增强

- **界面与布局**：大量界面采用 Material 3 Expressive（MD3E）风格，支持自定义「我的」页面卡片、自动侧边栏切换、全屏播放器布局编辑与宽屏双栏比例调节。
- **播放与小窗**：支持应用内画中画小窗（拖动、捏合/滚轮缩放、直播小窗控制栏、SponsorBlock 跳过）、倍速上滑锁定、半屏/全屏独立默认画质、自定义 CDN 节点与测速、实时音量增强。
- **字幕、AI 与离线缓存**：支持双语字幕与副字幕独立样式、OpenAI 兼容 API 的 AI 字幕分析与对话、离线缓存文件夹视图与 CC 字幕/高能进度条离线恢复。
- **弹幕与多维度过滤**：类 Pakku 合并弹幕放大、可视化弹幕屏蔽规则与导入导出、本地高斯核高能进度条；支持推荐流 / 动态流 / 评论区细粒度过滤与共享白名单、UP 主自定义备注（可替换昵称）。
- **字体与直播**：统一字体池（应用字体与弹幕字体共用、按哈希去重、支持 `.ttc`）、直播间粉丝勋章管理与 DLNA 投屏。

完整的产品功能列表与版本变更记录，请查阅上游 [Starfallan/PiliNara](https://github.com/Starfallan/PiliNara)。

## 界面预览

<div align="center">
  <img src="assets/screenshots/510shots_so.png" width="31%" alt="PiliNara mobile screenshot 1" />
  <img src="assets/screenshots/174shots_so.png" width="31%" alt="PiliNara mobile screenshot 2" />
  <img src="assets/screenshots/850shots_so.png" width="31%" alt="PiliNara mobile screenshot 3" />
  <br />
  <img src="assets/screenshots/main_screen.png" width="95%" alt="PiliNara widescreen screenshot" />
  <p><sub>注：以上为通用界面预览图，部分细节在 HarmonyOS 上可能因设备形态与系统适配略有差异。</sub></p>
</div>

## 下载与安装

- **获取安装包**：前往本仓库的 [Releases](https://github.com/dev4harmony/PiliNara/releases) 下载，或克隆本仓库在本地编译。
- **系统要求**：最低兼容 HarmonyOS **6.0.2（API 22）** 及以上版本。
- **安装说明**：GitHub Releases 提供的为未签名安装包（`PiliNara_ohos_<tag>_unsigned.hap`），需自行签名后安装，或通过 DevEco Studio 在本地编译安装。
- **社区交流**：QQ 群 **1106472996**。

## 提 Issue 注意事项

在提交 Issue 前，请先按问题归属分流：

- **鸿蒙版特有问题**（仅在 HarmonyOS 版本复现，上游 Android 等版本无此问题）：
  1. 先搜索 [dev4harmony/PiliNara 历史 Issue](https://github.com/dev4harmony/PiliNara/issues?q=is%3Aissue)，确认没有重复反馈。
  2. 确认已更新至最新版本，并排除网络、账号或个人设置问题。
  3. 通过本仓库的 Bug 反馈模板提交，尽量附上版本号、系统版本、设备型号及错误日志。
- **与鸿蒙平台无关的问题或新功能建议**：请前往产品上游 [Starfallan/PiliNara Issues](https://github.com/Starfallan/PiliNara/issues) 反馈。

## 本地编译与参与开发

> [!TIP]
> 当前项目编译目标已提升至 **API 26.0.0**（`targetSdkVersion: 26.0.0`），请前往华为开发者官网下载最新配套的 DevEco Studio 与 HarmonyOS SDK，避免编译异常。

### 1. 配置环境

1. 安装配套的 DevEco Studio 与 HarmonyOS SDK（API 26.0.0）。
2. 配置鸿蒙 Flutter **3.47.7** 环境（Dart `>=3.13.0`），参考 [CPF-Flutter/flutter_flutter (`oh-3.47.9-dev`)](https://gitcode.com/CPF-Flutter/flutter_flutter/tree/oh-3.47.9-dev)。

### 2. 预拉取产物并应用鸿蒙渲染补丁

首次构建前（或执行 `flutter upgrade` 后）执行一次即可，脚本幂等：

```bash
flutter precache --ohos

# macOS / Linux / Git Bash
bash tool/apply_patches.sh

# Windows (PowerShell)
powershell -ExecutionPolicy Bypass -File tool\apply_patches.ps1
```

补丁内容与原理详见 [tool/patches/README.md](tool/patches/README.md)。不应用该补丁也能编译通过，仅视频/网页的平台视图无法进入硬件合成。

### 3. 运行与打包

- **方式一：VS Code（推荐）**  
  直接使用仓库内的 VS Code 启动配置（F5）或运行 `build_hap` 任务（[.vscode/tasks.json](.vscode/tasks.json) 已串联 `precache_ohos → apply_patches → build_env → build_hap`，会自动写入应用所需环境变量）。
- **方式二：命令行构建**

  ```bash
  dart .vscode/build_env.dart
  flutter pub get
  flutter build hap --release --dart-define-from-file=.vscode/env.json
  ```

### 常见问题

- 若 `flutter pub get` 遇到类似 **`Package not available (the pubspec for image_picker 1.1.2 from git has version 1.0.2).`** 的报错，可参考[这篇掘金排查文章](https://juejin.cn/post/7602936997175132212)。

### 贡献说明

欢迎提交 PR 参与鸿蒙适配与问题修复！关于本仓库的鸿蒙适配层边界、上游同步策略、依赖覆盖说明与未适配 TODO 清单，请先阅读 [AGENT.md](AGENT.md)。

## 免责声明与许可证

- 本项目仅用于个人学习与技术测试，请于下载后 24 小时内删除。
- 项目所用接口均收集自公开途径，不提供任何破解或侵权内容；如有侵权请联系删除。
- 本项目遵循 [GNU General Public License v3.0 (GPL-3.0)](LICENSE) 开源协议。

## 致谢

- **上游项目**：[Starfallan/PiliNara](https://github.com/Starfallan/PiliNara)、[bggRGjQaUbCoE/PiliPlus](https://github.com/bggRGjQaUbCoE/PiliPlus)、[orz12/PiliPalaX](https://github.com/orz12/PiliPalaX)、[guozhigq/pilipala](https://github.com/guozhigq/pilipala)
- **鸿蒙适配与社区**：[dev4harmony/flutter-dev](https://github.com/orgs/dev4harmony/teams/flutter-dev) 成员、[dev4harmony/PiliPlus](https://github.com/dev4harmony/PiliPlus)、media_kit 鸿蒙适配者 [ErBW_s](https://github.com/ErBWs) 以及所有贡献者
- **核心开源依赖与参考**：[bilibili-API-collect](https://github.com/SocialSisterYi/bilibili-API-collect)、[flutter_meedu_videoplayer](https://github.com/zezo357/flutter_meedu_videoplayer)、[media-kit](https://github.com/media-kit/media-kit)、[dio](https://pub.dev/packages/dio) 等

## Star History

<a href="https://www.star-history.com/?repos=dev4harmony%2FPiliNara&type=date&legend=bottom-right">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/chart?repos=dev4harmony/PiliNara&type=date&theme=dark&legend=top-left" />
    <source media="(prefers-color-scheme: light)" srcset="https://api.star-history.com/chart?repos=dev4harmony/PiliNara&type=date&legend=top-left" />
    <img alt="Star History Chart" src="https://api.star-history.com/chart?repos=dev4harmony/PiliNara&type=date&legend=top-left" />
  </picture>
</a>
