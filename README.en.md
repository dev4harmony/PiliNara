<div align="center">
  <img width="160" height="160" src="assets/images/logo/logo.png" alt="PiliNara logo" />
  <h1>PiliNara for HarmonyOS / OpenHarmony</h1>
  <p>HarmonyOS / OpenHarmony port of <strong>PiliNara</strong>, a third-party Bilibili client built with Flutter</p>

  <p>
    <a href="README.md">简体中文</a> | <strong>English</strong>
  </p>

  <p>
    <a href="https://github.com/dev4harmony/PiliNara/releases"><img src="https://img.shields.io/github/v/release/dev4harmony/PiliNara?include_prereleases" alt="GitHub Release" /></a>
    <a href="https://github.com/dev4harmony/PiliNara/stargazers"><img src="https://img.shields.io/github/stars/dev4harmony/PiliNara" alt="GitHub Stars" /></a>
    <a href="https://github.com/dev4harmony/PiliNara/releases"><img src="https://img.shields.io/github/downloads/dev4harmony/PiliNara/total" alt="GitHub Downloads" /></a>
    <a href="LICENSE"><img src="https://img.shields.io/github/license/dev4harmony/PiliNara" alt="License" /></a>
  </p>

  <p>Maintained by <a href="https://github.com/orgs/dev4harmony/teams/flutter-dev">dev4harmony/flutter-dev</a> · QQ Group: <strong>1106472996</strong></p>
  <p>
    <a href="#download--installation">Download &amp; Install</a> ·
    <a href="#highlights">Highlights</a> ·
    <a href="#build--development">Build &amp; Contributing</a>
  </p>
</div>

> [!CAUTION]
> **Read before opening an Issue or Pull Request:**
> This repository focuses exclusively on **porting [Starfallan/PiliNara](https://github.com/Starfallan/PiliNara) to HarmonyOS / OpenHarmony** and syncing regularly with upstream. **It does not handle non-HarmonyOS platforms or add/alter platform-independent product features.**
>
> - Bugs reproducible only on HarmonyOS (not on Android or other platforms), or feature requests that rely on **HarmonyOS system / device-exclusive capabilities** → open an issue here
> - General feature requests, UI/UX changes, cross-platform bugs, or Android / iOS / desktop issues → report upstream at **[Starfallan/PiliNara Issues](https://github.com/Starfallan/PiliNara/issues)**
> - PRs for platform-independent features or upstream bugs → submit upstream first to avoid ongoing merge conflicts.

## Overview & Upstream Relationship

This repository (`dev4harmony/PiliNara`) combines the product codebase of [Starfallan/PiliNara](https://github.com/Starfallan/PiliNara) with the HarmonyOS platform adaptation layer from [dev4harmony/PiliPlus](https://github.com/dev4harmony/PiliPlus) to bring PiliNara to HarmonyOS / OpenHarmony devices.

| Repository | Role / Relationship | What Belongs Here |
| --- | --- | --- |
| [dev4harmony/PiliNara](https://github.com/dev4harmony/PiliNara) (this repo, `ohos` branch) | **HarmonyOS port of PiliNara**; bundle name `com.dev4harmony.pilinara`, can coexist with PiliPlus HarmonyOS | **HarmonyOS-specific bugs**, **HarmonyOS-exclusive capability requests**, and **HarmonyOS adaptation PRs** only |
| [Starfallan/PiliNara](https://github.com/Starfallan/PiliNara) | **Product upstream**: provides all features, UI, and PiliNara-specific enhancements | General feature requests, UI/UX changes, cross-platform bugs, Android/iOS/desktop builds, and general PRs |
| [dev4harmony/PiliPlus](https://github.com/dev4harmony/PiliPlus) (`ohos` branch) | **HarmonyOS adaptation source**: provides the HarmonyOS platform bridge and native integration reference | Issues specific to PiliPlus HarmonyOS (independent bundle name, can coexist) |

## Highlights

### HarmonyOS Platform Adaptation

- **Multi-form-factor support**: Adapted for HarmonyOS phones, tablets, foldables, and 2-in-1 devices (`phone` / `tablet` / `2in1`), with dedicated handling for fold state, orientation, and cutout safe areas.
- **Coexistence & App Cloning**: Uses the independent bundle name `com.dev4harmony.pilinara` so it can be installed alongside PiliPlus HarmonyOS, and supports app cloning (up to 5 instances).
- **Native system integration**: Supports system Picture-in-Picture (PiP), cross-device continuation, background audio playback & offline caching, and deep links (`bilibili://`, `bilibili.com`, `b23.tv`).
- **Hardware composition optimization**: Includes Flutter engine rendering patches so video and WebView platform views can enter RenderService hardware composition whenever possible (see [tool/patches/README.md](tool/patches/README.md)).
- **Settings compatibility**: Supports importing settings and data from PiliPlus and exporting them back to PiliPlus.

<details>
<summary><strong>Inherited Upstream PiliNara Enhancements (click to expand)</strong></summary>

- **UI & layout**: Material 3 Expressive (MD3E) styling across screens, customizable "Mine" page cards, automatic sidebar switching, fullscreen player layout editor, and adjustable widescreen split ratio.
- **Playback & mini-player**: In-app PiP mini-player (drag, pinch/wheel zoom, live stream controls, SponsorBlock auto-skip), swipe-up speed lock, separate default quality for portrait/fullscreen, custom CDN node selection with latency testing, and real-time volume boost.
- **Subtitles, AI & offline cache**: Dual subtitles with independent secondary styling, AI subtitle analysis & chat via OpenAI-compatible APIs, folder-based offline cache management, and offline CC subtitles / high-energy progress bar support.
- **Danmaku & filtering**: Pakku-style duplicate danmaku merging and scaling, visual regex blocklist with import/export, local Gaussian-kernel danmaku density bar, plus granular filtering and shared whitelists for recommendations, dynamics, and comments, alongside custom creator notes.
- **Fonts & live rooms**: Unified deduplicated font pool (shared by app UI and danmaku, with `.ttc` support), live room fan-medal management, and DLNA casting.

For the full feature list and detailed release history, see upstream [Starfallan/PiliNara](https://github.com/Starfallan/PiliNara).

</details>

## Screenshots

<div align="center">
  <img src="assets/screenshots/510shots_so.png" width="31%" alt="PiliNara mobile screenshot 1" />
  <img src="assets/screenshots/174shots_so.png" width="31%" alt="PiliNara mobile screenshot 2" />
  <img src="assets/screenshots/850shots_so.png" width="31%" alt="PiliNara mobile screenshot 3" />
  <br />
  <img src="assets/screenshots/main_screen.png" width="95%" alt="PiliNara widescreen screenshot" />
  <p><sub>Note: General UI previews; minor visual details on HarmonyOS may vary depending on device form factor and system adaptation.</sub></p>
</div>

## Download & Installation

- **Prebuilt packages**: Download from [Releases](https://github.com/dev4harmony/PiliNara/releases), or clone the repository and build locally.
- **System requirements**: HarmonyOS **6.0.2 (API 22)** or later.
- **Installation note**: GitHub Releases distribute unsigned packages (`PiliNara_ohos_<tag>_unsigned.hap`). Sign the package yourself before installing, or build and install locally via DevEco Studio.
- **Community**: QQ Group **1106472996**.

## Build & Development

> [!TIP]
> The compile target SDK has been updated to **API 26.0.0** (`targetSdkVersion: 26.0.0`). Please install the latest matching DevEco Studio and HarmonyOS SDK from Huawei's official developer portal to avoid build failures.

### 1. Set Up Environment

1. Install DevEco Studio and the HarmonyOS SDK (API 26.0.0).
2. Set up the HarmonyOS Flutter **3.47.7** toolchain (Dart `>=3.13.0`); see [CPF-Flutter/flutter_flutter (`oh-3.47.9-dev`)](https://gitcode.com/CPF-Flutter/flutter_flutter/tree/oh-3.47.9-dev).

### 2. Precache Artifacts & Apply Rendering Patches

Run once before your first build (and again after `flutter upgrade`); the script is idempotent:

```bash
flutter precache --ohos

# macOS / Linux / Git Bash
bash tool/apply_patches.sh

# Windows (PowerShell)
powershell -ExecutionPolicy Bypass -File tool\apply_patches.ps1
```

See [tool/patches/README.md](tool/patches/README.md) for technical details. The project can still compile without these patches, but video and WebView platform views will not enter hardware composition.

### 3. Run & Build

- **Option A: VS Code (Recommended)**  
  Use the included VS Code launch configuration (F5) or run the `build_hap` task. [.vscode/tasks.json](.vscode/tasks.json) automatically chains `precache_ohos → apply_patches → build_env → build_hap` so required build environment variables are injected.
- **Option B: Command Line**

  ```bash
  dart .vscode/build_env.dart
  flutter pub get
  flutter build hap --release --dart-define-from-file=.vscode/env.json
  ```

### Troubleshooting

- If `flutter pub get` fails with **`Package not available (the pubspec for image_picker 1.1.2 from git has version 1.0.2).`**, see [this Juejin guide](https://juejin.cn/post/7602936997175132212).

### Contributing

Pull requests for **HarmonyOS platform adaptation, HarmonyOS-only bug fixes, and HarmonyOS-exclusive native capabilities** are very welcome! Before opening a PR:

- **Check repository scope first**: Platform-independent features, general UI changes, and cross-platform bug fixes should be submitted upstream to [Starfallan/PiliNara](https://github.com/Starfallan/PiliNara) first. Keeping shared business logic aligned avoids recurring merge conflicts during upstream syncs.
- **Follow repository guidelines**: Read [AGENT.md](AGENT.md) for the HarmonyOS adaptation layer boundaries, upstream sync workflow, dependency override rules, and required checks, and complete the PR template checklist.

## Disclaimer & License

- This project is developed for personal learning and testing purposes only. Please delete it within 24 hours of downloading.
- All APIs used are collected from publicly available sources; this project does not provide any cracked or infringing content. Please contact us for removal if any infringement exists.
- Licensed under the [GNU General Public License v3.0 (GPL-3.0)](LICENSE).

## Acknowledgements

- **Upstream projects**: [Starfallan/PiliNara](https://github.com/Starfallan/PiliNara), [bggRGjQaUbCoE/PiliPlus](https://github.com/bggRGjQaUbCoE/PiliPlus), [orz12/PiliPalaX](https://github.com/orz12/PiliPalaX), [guozhigq/pilipala](https://github.com/guozhigq/pilipala)
- **HarmonyOS port & community**: Members of [dev4harmony/flutter-dev](https://github.com/orgs/dev4harmony/teams/flutter-dev), [dev4harmony/PiliPlus](https://github.com/dev4harmony/PiliPlus), [ErBW_s](https://github.com/ErBWs) (media_kit HarmonyOS adaptation), and all contributors
- **Core open-source libraries & references**: [bilibili-API-collect](https://github.com/SocialSisterYi/bilibili-API-collect), [flutter_meedu_videoplayer](https://github.com/zezo357/flutter_meedu_videoplayer), [media-kit](https://github.com/media-kit/media-kit), [dio](https://pub.dev/packages/dio), and others

## Star History

<a href="https://www.star-history.com/?repos=dev4harmony%2FPiliNara&type=date&legend=bottom-right">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/chart?repos=dev4harmony/PiliNara&type=date&theme=dark&legend=top-left" />
    <source media="(prefers-color-scheme: light)" srcset="https://api.star-history.com/chart?repos=dev4harmony/PiliNara&type=date&legend=top-left" />
    <img alt="Star History Chart" src="https://api.star-history.com/chart?repos=dev4harmony/PiliNara&type=date&legend=top-left" />
  </picture>
</a>
