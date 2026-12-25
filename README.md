# CampusBoard · 校园信息台 (iOS 17+)

> **Live Launch Page & iOS Install Hub**: [https://dam-creator.github.io/CampusBoard/](https://dam-creator.github.io/CampusBoard/)

Native SwiftUI iOS client for Beijing University of Posts and Telecommunications (**BUPT**), crafted in a five-layer liquid monochrome glass aesthetic (light & dark mode).

---

## Highlights

- **37 Organized Campus Channels** (`ChannelsView` / `ChannelCatalog`): 20 BUPT colleges, 8 official university offices, and 9 student/campus feeds with instant pinyin-initial search, favorites, and pinned "My College" filtering.
- **Dual-Source Intelligence Feed** (`FeedStore` / `FeedView` / `FeedDetailView`): Built-in public feed with configurable custom JSON source fallback, `ETag` / `If-None-Match` (`304 Not Modified`) delta sync, off-main-thread decoding, full-text galleries, and automatic campus location/time extraction (`mapEvents`).
- **100% Direct Academic Core — Zero Relay** (`JWGLClient` / `JWGLCrypto` / `KeychainHelper` / `AcademicsView`): Connects directly over HTTPS to `jwglweixin.bupt.edu.cn`. Passwords are encrypted locally with `CommonCrypto` AES-128-ECB + double Base64 and stored strictly in iOS Keychain (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`).
  - **Timetable**: Weekly 5/7-day monochrome grid + day-list toggle, weeks 1–20 switcher, glass course detail cards.
  - **Exams**: Obsidian countdown hero card, seat & venue details, RFC 5545 (`Asia/Shanghai`) `.ics` Apple Calendar export.
  - **Grades**: Weighted GPA dashboard, weighted average, total credits, and sortable course breakdown.
- **Shared Local Tasks** (`TaskStore` / `ChecklistView`): One-tap capture from any campus notice, exam, or course with live deadline countdown pills.

---

## Install on iOS

Visit the interactive mobile launch page: **[dam-creator.github.io/CampusBoard](https://dam-creator.github.io/CampusBoard/)**

- **SideStore (Recommended — 7-day on-device auto-refresh)**: Add source `https://dam-creator.github.io/CampusBoard/source.json`
- **AltStore / Sideloadly / TrollStore**: Download `docs/downloads/CampusBoard-1.0.0.ipa` (~1.4 MB, pure `arm64`, zero external SDKs)
- **Build from Source (Xcode 16+)**:
  1. Open `CampusBoard.xcodeproj` in Xcode 16 or newer.
  2. Create a local `LocalSigning.xcconfig` (gitignored) with `DEVELOPMENT_TEAM = <YOUR_TEAM_ID>`, or select your Personal Team under **Signing & Capabilities**.
  3. Select your iPhone and press `⌘R`.

---

## Packaging & Releasing

```bash
# Build clean unsigned arm64 Release .ipa, verify 8 integrity/privacy checks, and sync docs/
./scripts/package_ipa.sh
```

## Privacy & Security

- Zero analytics, zero tracking SDKs, zero third-party academic proxy servers.
- Academic credentials never leave the device except encrypted straight to BUPT's official mobile academic endpoint.
- Automated build verification enforces 0 leaked local paths, 0 personal Team IDs, and 0 embedded signing profiles inside distributed `.ipa` builds.
