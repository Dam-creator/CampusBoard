# Byra · 校园信息台 (iOS 17+)

> **Live Launch Page & iOS Install Hub**: [https://dam-creator.github.io/CampusBoard/](https://dam-creator.github.io/CampusBoard/)

Native SwiftUI iOS client for Beijing University of Posts and Telecommunications (**BUPT**), crafted in a five-layer liquid monochrome glass aesthetic (light & dark mode).

---

## Highlights

- **37 Organized Campus Channels** (`ChannelsView` / `ChannelCatalog`): 20 BUPT colleges, 8 official university offices, and 9 student/campus feeds with instant pinyin-initial search, favorites, and pinned "My College" filtering.
- **Dual-Source Intelligence Feed** (`FeedStore` / `FeedView` / `FeedDetailView`): Ten direct university sections, optional WeChat enrichment, custom JSON feeds, independent offline caches, `ETag` / `If-None-Match` (`304 Not Modified`) delta sync, off-main-thread decoding, full-text galleries, and automatic campus location/time extraction (`mapEvents`).
- **100% Direct Academic Core — Zero Relay** (`JWGLClient` / `JWGLCrypto` / `KeychainHelper` / `AcademicsView`): Connects directly over HTTPS to `jwglweixin.bupt.edu.cn`. Passwords are encrypted locally with `CommonCrypto` AES-128-ECB + double Base64 and stored strictly in iOS Keychain (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`).
  - **Timetable**: Weekly 5/7-day monochrome grid + day-list toggle, weeks 1–20 switcher, glass course detail cards.
  - **Exams**: Obsidian countdown hero card, seat & venue details, RFC 5545 (`Asia/Shanghai`) `.ics` Apple Calendar export.
  - **Grades**: Weighted GPA dashboard, weighted average, total credits, and sortable course breakdown.
- **Shared Local Tasks** (`TaskStore` / `ChecklistView`): One-tap capture from any campus notice, exam, or course with live deadline countdown pills.

---

## Install on iOS

Visit the interactive mobile launch page: **[dam-creator.github.io/CampusBoard](https://dam-creator.github.io/CampusBoard/)**

- **SideStore (after initial setup)**: Add source `https://dam-creator.github.io/CampusBoard/source.json`
- **AltStore / Sideloadly / TrollStore**: Download `docs/downloads/CampusBoard-latest.ipa` (pure `arm64`, zero external SDKs)
- **Build from Source (Xcode 16+)**:
  1. Open `CampusBoard.xcodeproj` in Xcode 16 or newer.
  2. Create a local `LocalSigning.xcconfig` (gitignored) with `DEVELOPMENT_TEAM = <YOUR_TEAM_ID>`, or select your Personal Team under **Signing & Capabilities**.
  3. Select your iPhone and press `⌘R`.

---

## Byra 2.4 同步与更新

- 「今日」右上角云朵 → 「服务与数据源」可同步、查看各栏目状态或检查更新。默认直连北邮校办、学生处、后勤部、教务部、未来学院和数学学院的 10 个公开栏目。37 个频道入口保留，公众号文章和活动地图需另开「补充公众号文章」。原站网页版和网页订阅仍由用户主动打开。
- 采集器位于 `CampusBoard/OfficialFeed.swift`。每个栏目定义稳定 ID、频道映射和地址。新增栏目时验证日期、链接和同源限制，给 `Tests/FeedChecks.swift` 添加页面片段。无须托管抓取服务器或使用教务账号。每个栏目单独缓存，发布日期来自网站。
- 手动同步或启动会更新。返回前台时视上次结果间隔重试，丢网后恢复时失败的同步可自动重试。可选补充和自定义源独立缓存。自建 HTTPS JSON 可使用顶层数组或含 items 的对象，例如 `[{"title":"校园讲座","account":"北邮微教务","time":"2026-12-26","url":"https://jwbs.bupt.edu.cn/"}]`。
- `bash scripts/test_feed.sh` 运行离线回归并校验仓库中的最新 IPA。附加 `--live` 实测官网栏目和已上线更新包，`--fixture /path/to/articles.json` 可测试自己的 JSON 样本。
- 无线更新可在已配置 SideStore 的设备上从 App 发起，下载、签名和安装由 SideStore 完成。另一个入口会下载本地文件并用清单中的大小和 SHA-256 校验，用于保存或分享。两个入口独立。清单和包由同一仓库托管，散列校验不能替代签名。参考 [SideStore 安装要求](https://docs.sidestore.io/docs/installation/prerequisites) 和 [URL Scheme](https://docs.sidestore.io/docs/advanced/url-schema)。
- 2.3 尚无新入口。已配对 iPhone 与 Mac 在同一可用网络时，先用 `bash scripts/auto_resign_iphone.sh --check` 查看连通性，再用 `--update` 让 Xcode 按原账号安装当前项目。若更换签名或应用标识，可能另装一个副本，请保留原 App 和本地资料。个人签名仍有有效期。
- 发布前更新 `CampusBoard.xcconfig` 的版本和构建号，执行打包脚本并测试，确认后同步源码与 docs 到发布仓库。2.4 只信任本仓库的指定下载路径。更换发布主机时同时修改 `AppUpdate.swift`。默认打包只生成本地文件，指定 `--sync-mirror` 才会同步 Mac 的自动续签镜像。

## Packaging & Releasing

```bash
# Build clean unsigned arm64 Release .ipa, verify 8 integrity/privacy checks, and sync docs/
./scripts/package_ipa.sh
```

## Privacy & Security

- Usage statistics are off by default. The app reads the service switch from the release site. A user must opt in before any activity is reported. The report contains the current date, version and independent random codes renewed daily, weekly and monthly. Changing the destination requires a new choice. No course data, account, hardware identifier, notes, or advertising SDK is involved.
- The app checks for updates on launch and when returning to the foreground, at most every six hours after a successful check. A dismissed version can be shown again after 24 hours. Manual checks remain available.
- Academic credentials never leave the device except encrypted straight to BUPT's official mobile academic endpoint.
- Automated build verification enforces 0 leaked local paths, 0 personal Team IDs, and 0 embedded signing profiles inside distributed `.ipa` builds.
