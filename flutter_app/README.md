# ARCHiVES — 桌面版（Flutter）

Swift 版 ARCHiVES 的跨平台复刻，支持 macOS / Windows / Linux。界面文案、偏好设置、
7zz 优先 + Dart 兜底的归档引擎、文件名简化、分卷合并等逻辑都与原版一致，
另外新增了 8 种语言（fr / en / it / es / zh-Hans / zh-Hant / ja / ko）与语言切换开关。
本版**不含**上游更新检查。

## 构建

```bash
# macOS（一键：清理 → 编译 → 生成图标 → 装配 → 复制到 dist → 再清理）
./build_macos.command          # 产物：dist/ARCHiVES.app

# 其它平台
flutter build windows --release
flutter build linux --release
```

`build_macos.command` 会做这些事：找到可用的 Flutter 与 CocoaPods、清掉 `build/` 与
`flutter_build/`、把 `assets/icon/app_icon.svg` 生成各平台图标、`flutter build macos --release`、
用 `ditto` 拷到 `flutter_build/` 改名成 `ARCHiVES.app`、把 `macos/Runner/Services/*.lproj`
的服务标题装进包、按需嵌入 `7zz`、ad-hoc 重签、拷到 `dist/`、向 LaunchServices 与 pbs 注册，
最后再清一轮 `build/`。`third_party/7zz` 存在时会自动嵌进 `Contents/Resources/`（或设 `ARCHIVES_7ZZ` 指定其它路径）。

依赖拉取用 `./pub_get.command`（内部走 `tool/pub_get_fast.sh`）：pubspec 指纹命中直接跳过，
否则依次尝试离线缓存 → CFUG 镜像 → pub.dev → `flutter pub get` 兜底。

## 系统集成

程序接受两种外部入口：命令行参数（`ARCHiVES [--extract|-x] [--create|-c] [--create-protected] <路径>…`）
和 macOS 原生打开事件。桌面上双击、右键菜单、`open -a` 都走同一条 Dart 通道（`lib/services/native_open.dart`）。

### macOS

已内置，无需手工操作（默认应用可在设置里可视化调整，见下）：

- **文件关联**：`Info.plist` 声明 `CFBundleDocumentTypes`（zip / rar / 7z / tar / gz / tgz / bz2 / xz / zst / lz / lzma / cab / cpio / xar / 001 / r00 等，rank = Alternate，不抢占系统默认），并导入 `com.rarlab.rar-archive`、`org.7-zip.7-zip-archive` 等 UTI。
- **`打开方式`**：双击或「打开方式 › ARCHiVES」→ `application(_:open:)` → 原生桥 → Dart 判定：全是压缩包就解压，否则打包。
- **右键 › 服务**：`NSServices` 三条 —— 解压 ARCHiVE / 创建 ARCHiVE / 创建加密 ARCHiVE…，标题随系统语言切换（8 语言 `InfoPlist.strings`）。
- 构建脚本结束时自动 `lsregister -f` 与 `pbs -update`，让 Finder 立即看到新版本。

已验证：`open -a dist/ARCHiVES.app a.zip b.zip` 冷启动可一次解压多个包且不重复；
`--extract`、`--create` 参数分别产出解压目录与 `src.zip`；pbs 已登记三条服务且标题为法文（当前系统语言）。

#### 默认应用（双击 / 「打开方式」）

设置页的「Finder 集成」卡片会读出每个后缀当前由谁打开，并把已归属 ARCHiVES 的标绿：

- 顶部计数 `16/16 种格式`：当前归 ARCHiVES 的数量 / 能识别的数量。
- 每个后缀一枚徽章：绿色是 ARCHiVES 自己；灰色则显示实际打开它的程序名（如 `Archive Utility`）。

**「设为默认」**：一次调用 `NSWorkspace.setDefaultApplication(at:toOpen: UTType)`（macOS 12+，
旧系统回落 `LSSetDefaultRoleHandlerForContentType`），成功后立刻重读状态并显示
「ARCHiVES 现在是 16/16 种格式的默认应用」。`zst` / `lz` / `lzma` 系统原本没有 UTI，
在 `Info.plist` 里用 `UTImportedTypeDeclarations` 声明后才能被设置，所以也在列表里。

判断"是不是我"用 bundle id 比较、不用路径：`dist/`、`/Applications/` 多个副本共用同一 id。

Windows / Linux 上这张卡片只保留文字说明与系统设置入口，默认程序由安装脚本（`xdg-mime default`、
注册表 `ProgID`）负责。

### Windows

```powershell
flutter build windows --release
powershell -ExecutionPolicy Bypass -File windows\register_associations.ps1
# 或者双击 windows\register_associations.cmd；卸载加 -Uninstall
```

只写 `HKEY_CURRENT_USER`，不需要管理员权限、不改动别人账户：注册 ProgID、
18 个扩展名的 `OpenWithProgids`、右键「Extraire avec ARCHiVES」（`--extract "%1"`）
以及文件/文件夹上的「Créer une ARCHiVE avec ARCHiVES」（`--create "%1"`）。
注意：资源管理器对多选文件是逐个启动进程，因此一次会开多个窗口/多个任务。

### Linux

```bash
flutter build linux --release
./linux/install_desktop.sh            # 装到 ~/.local/bin 与 ~/.local/share
./linux/install_desktop.sh --default  # 顺便设为 zip/7z/rar/... 的默认程序
```

安装 `.desktop`（MimeType 覆盖 zip/7z/rar/tar/gz/bz2/xz/zstd/lzma/cab/cpio/xar）、
hicolor 图标，以及 KDE Dolphin 的右键菜单 `linux/kio/archives_servicemenu.desktop`。
GNOME / Nautilus 的右键菜单由「打开方式」与压缩包类型自动提供。

## 文件权限与时间

解压和压缩都尽量保真，与 Swift 版（libarchive）对齐：

- **7zz 路径**（有 7zz 时）：`-snl` 保存符号链接、归档时跳过 `.DS_Store`，权限位、时间戳、符号链接由 7zz 原生处理。
- **Dart 路径**（无 7zz 的兜底）：解压时恢复文件的可执行位与修改时间、目录的完整权限与时间（目录时间在内容写完后统一回填）；创建 zip 时把 `mode` 与修改时间写进条目。
- 单测 `test/attributes_test.dart`：用 7zz 造一个含 0755 脚本和 0644 文本的 zip，解压后校验可执行位回来、普通文件不会变可执行、`2020-01-02` 的时间保留；再反向校验自建的 zip 能被自己解出权限与年份。

## 7zz（压缩引擎）

7z / RAR / 密码（zip AES、7z 加密）只有外部 7zz 能做，Dart 引擎只兜底 zip/tar/gz/bz2/xz/zst。
官方 7-Zip 26.06 的二进制用脚本拉取，不入库（`third_party/` 下的二进制已 gitignore）：

```bash
./tool/fetch_7zz.sh            # 当前平台
./tool/fetch_7zz.sh all        # macOS + Linux x64/arm64 + Windows
```

- **macOS** → `third_party/7zz`，把官方 arm64 与 x86_64 两个包里的 7zz 用 `lipo` 合成 universal，
  构建时嵌进 `Contents/Resources/7zz` 并单独 ad-hoc 签名（不签会启动失败）。
- **Linux** → `third_party/linux-x64/7zz`、`third_party/linux-arm64/7zz`，`install_desktop.sh` 会拷到二进制旁边。
- **Windows** → `third_party/windows/7za.exe`（官方 extra 包里的独立版，不是安装器），
  拷到 `ARCHiVES.exe` 同目录即可被识别，或用 `ARCHIVES_7ZZ` 指定。

GitHub 直连经常只有几 KB/s，脚本按 `直连 → gh-proxy → ghproxy.net → ghfast.top` 依次尝试。
7-Zip 为 LGPL（含 unRAR 限制），许可证随二进制放在 `third_party/7zz-License.txt`，也会一并进包。

## 已知限制

- Finder 服务标题跟随**系统语言**，不跟应用内的语言开关（这是 `InfoPlist.strings` 的机制）。
- 密码（创建/解压）与 RAR 依赖 7zz；macOS 包内已自带 universal 7zz，Windows/Linux 需按上面的脚本放一份。
- Windows / Linux 的关联脚本已写好，但尚未在真机上跑过完整流程。

## 图标

`assets/icon/app_icon.svg` 是唯一源文件，用 [desktop_icon_kit](https://pub.dev/packages/desktop_icon_kit) 生成：

```bash
dart run desktop_icon_kit:gen_icons     # 生成 macOS appiconset / Windows ico / Linux app_icon.h
```

（若该命令在本机卡在 `frontend_server_aot`，可直接 `dart <pub-cache>/.../bin/gen_icons.dart`。）
