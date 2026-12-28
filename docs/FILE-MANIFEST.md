# Complete source file manifest

60 files. Generated projects and build caches are excluded.

| File | Responsibility |
|---|---|
| `.gitattributes` | UTF-8 text / LF policy and binary PNG attributes |
| `.github/workflows/ios-unsigned-ipa.yml` | ios-custom push / manual GitHub macOS build and artifact upload |
| `.gitignore` | Exclude generated projects, builds, signatures and local caches |
| `App/AppModel.swift` | MainActor book list, import/trash operations and fixed user-visible errors |
| `App/Library/DocumentPicker.swift` | Security-scoped Files / folder multi-selection UIKit bridge |
| `App/Library/LibraryStore.swift` | Serial coordinated copy, streaming fingerprint, journal/index/progress and recovery |
| `App/Library/LibraryView.swift` | Library tabs, covers, sorting, import controls and reader presentation |
| `App/Library/ThumbnailService.swift` | Independent bounded cover rendering and atomic JPEG cache |
| `App/Library/TrashView.swift` | Restore and explicitly confirmed permanent deletion |
| `App/LocalViewerReaderApp.swift` | Unique SwiftUI entry, document-open URLs and scene lifecycle |
| `App/Reader/AutoTurnDriver.swift` | Weak-proxy CADisplayLink, unified stop, panel timer and idle-timer restoration |
| `App/Reader/ContentsView.swift` | Filename first row, nearest chapter, case-insensitive search and page jump |
| `App/Reader/ImagePageSource.swift` | Natural-sorted image/folder/CBZ sources, safe ComicInfo and ImageIO downsampling |
| `App/Reader/PDFPageSource.swift` | PDF validation, bounded outline traversal, crop/rotation aspect and serial thumbnails |
| `App/Reader/ReaderCanvas.swift` | Stable UIKit collection/zoom canvas, RTL/dual layouts, cancellation and bounded prefetch |
| `App/Reader/ReaderGestures.swift` | Immediate taps, hold ownership, locked direction, playback double-tap, pinch and edge TOC |
| `App/Reader/ReaderScreen.swift` | Fullscreen reader, return/menu/layout/charset controls and lifecycle stops |
| `App/Reader/ReaderSession.swift` | Document generation, render pipeline/cache, anchors and debounced persistence |
| `App/Reader/SpeedPanel.swift` | 72pt speed rail, collapse/expand handle, mode labels and reset |
| `App/Reader/TextPageSource.swift` | Bounded local TXT load, per-book charset, chapter/page mapping and CoreText rendering |
| `App/Reader/TextPaginator.swift` | CoreText page boundaries and actual line UTF-16/fraction anchors |
| `App/Settings/DiagnosticsService.swift` | Shared offline probes, bounded timeout return, foreground scheduling and stale-result discard |
| `App/Settings/DiagnosticsView.swift` | Explicit report copy and localized fixed probe statuses |
| `App/Settings/ReaderPreferences.swift` | Stable Android preference keys/defaults, legacy migration and independent mode memory |
| `App/Settings/SettingsView.swift` | Bilingual gesture, zoom, spread and text controls |
| `Config/Info.plist` | App identity, document types, launch scene, orientations and build channel |
| `Core/AutoTurnMachine.swift` | UI-free hold/play/stop state and frame integration |
| `Core/ChapterParser.swift` | Unicode heading rules, normalized offsets and printed-contents folding |
| `Core/ComicInfoParser.swift` | Bounded XML metadata and DTD/external-entity rejection |
| `Core/DiagnosticReport.swift` | Strict typed whitelist shared by JSON and Markdown |
| `Core/LibraryModels.swift` | Book, UUID identity, progress, contents and fixed document error types |
| `Core/ProbeFixtures.swift` | Small deterministic Stored / Deflate / PNG diagnostic fixtures |
| `Core/ReaderRules.swift` | Speed curve, stable enum values, tap zones, direction lock, double-tap tracking |
| `Core/SpreadLayout.swift` | Real-page / spread mapping, RTL pairs and single-cover slots |
| `Core/TextDecoder.swift` | BOM and sample detection, CF Chinese encodings, bounded text decoding |
| `Core/ZIPReader.swift` | Random-access central/local headers, bounded streaming Deflate and CRC32 |
| `LICENSE` | GPL-3.0 license carried from the upstream project |
| `NOTICE` | Native implementation notice and full txtautotoc MIT attribution |
| `Package.swift` | Local ReaderCore package and independent macOS XCTest target |
| `README.md` | Build/use instructions, feature contracts, safety limits and acceptance boundary |
| `Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png` | Original 1024x1024 RGB opaque book icon |
| `Resources/Assets.xcassets/AppIcon.appiconset/Contents.json` | Universal iOS icon declaration |
| `Resources/Assets.xcassets/Contents.json` | Asset catalog metadata |
| `Resources/PrivacyInfo.xcprivacy` | No collection/tracking; private UserDefaults required reason |
| `Resources/en.lproj/Localizable.strings` | 106 English classic localization keys |
| `Resources/zh-Hans.lproj/Localizable.strings` | 106 Simplified Chinese classic localization keys |
| `Tests/ReaderCoreTests/ArchiveTests.swift` | Stored/Deflate/descriptors, malformed/unsafe archive and CRC tests |
| `Tests/ReaderCoreTests/DocumentTests.swift` | Encoding boundaries, chapter vocabulary/folding and XML security tests |
| `Tests/ReaderCoreTests/GestureTests.swift` | Threshold/lock, double-tap reset and frame/hold lifecycle tests |
| `Tests/ReaderCoreTests/PrivacyTests.swift` | Exact report whitelist, statuses and negative disclosure strings |
| `Tests/ReaderCoreTests/ReaderRulesTests.swift` | Curve, persistence, independent mode memory, tap regions and spread round trips |
| `codemagic.yaml` | Codemagic Xcode 16.4 / M2 build using the shared script |
| `docs/FILE-MANIFEST.md` | Complete final source file list with individual responsibilities |
| `docs/VALIDATION.md` | Checks performed, test coverage, self-review corrections and cloud/device risk matrix |
| `docs/windows-verification.txt` | Captured actual Windows verifier and Git Bash outputs |
| `project.yml` | Pinned XcodeGen target / scheme / Swift 5 / iOS 16 settings |
| `scripts/build-unsigned-ipa.sh` | Verify, swift test, build, assert unsigned IOS arm64, package and hash IPA |
| `scripts/generate-assets.py` | Reproduce opaque RGB icon and fixed offline probe data using stdlib |
| `scripts/install-xcodegen.sh` | Download official pinned XcodeGen, verify full SHA-256 and generate project |
| `scripts/verify-ios.py` | Offline structure / syntax / ownership / resource / hygiene verifier; stdlib cloud path |
