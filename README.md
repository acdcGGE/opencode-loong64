# opencode-loong64

opencode 的 LoongArch64（loong64，glibc ≤ 2.38）构建配方：包含 `1.19.6`、`2.5.1`（`@opencode/cli` 新结构）、`cli-rs`（`opencode-native`，`cli-rs-v0.1.0-preview.6`）以及 `2.5.1` desktop（Electron）桌面端。仓库只含补丁、脚本与说明，不含上游源码和二进制。

## 目录

```
.
├── README.md
├── patches
│   ├── opencode-1.19.6-loong64.patch          # 1.19.6 适配
│   ├── opencode-2.5.1-loong64.patch           # 2.5.1 适配（cli/process-daemon/ws/架构校验）
│   ├── opencode-2.5.1-desktop-loong64.patch   # 2.5.1 desktop（Electron）适配
│   ├── builder-util-26.15.3-loong64.patch     # electron-builder 的 Arch 枚举增加 loong64
│   ├── opentui-loong64.patch                  # opentui 0.9.13 / 0.9.15 build.zig（__loongarch_grlen + ghosttyVt）
│   ├── opentui-sys-0.9.15-loongarch64.patch   # opentui-sys crate 增加 loongarch64 target
│   └── nix-0.25.1-loongarch64.patch           # bun-pty 依赖的 nix 0.25.1 ioctl cfg
└── scripts
    ├── check-glibc.sh                # 校验 ELF 的 GLIBC 需求上限
    ├── fetch-bun.sh                  # 获取 phorcys/bun-loong64 预编译 bun 1.4.0
    ├── build-opentui.sh              # 1.19.6: Zig 0.15.2 编译 opentui 0.4.5
    ├── build-opentui-zig.sh          # 2.5.1/cli-rs: Zig 0.17.1 编译 opentui 0.9.13 / 0.9.15
    ├── build-fff.sh                  # Rust 交叉编译 libfff_c.so
    ├── build-parcel-watcher.sh       # g++ 交叉编译 watcher.node
    ├── build-ripgrep.sh              # Rust 交叉编译 ripgrep 16.0.0
    ├── build-bun-pty-rust.sh         # Rust 交叉编译 bun-pty 的 librust_pty.so
    ├── build-opencode-pty.sh         # Rust + Ghostty(Zig 0.16.0) 编译 opencode-pty
    ├── build-deps.sh                 # 1.19.6 依赖
    ├── build-deps-251.sh             # 2.5.1 / cli-rs 依赖
    ├── build-opencode.sh             # 1.19.6 构建 + 打包
    ├── opencode-wrapper.sh           # opencode 启动 wrapper（运行时库路径 + 禁用 Bun JIT）
    ├── build-opencode-251.sh         # 2.5.1 构建 + 打包（含 .deb）
    ├── build-cli-rs.sh               # cli-rs 构建 + 打包（含 .deb）
    ├── lib-deb.sh                    # 公共 .deb 组装（dpkg-deb 或 ar + zstd）
    ├── make-opencode-cli-deb.sh      # 2.5.1 CLI/web .deb
    ├── make-opencode-native-deb.sh   # cli-rs（opencode-native）.deb
    ├── build-opencode-desktop.sh     # desktop 构建（Electron 43.7.7 + node-pty + electron-builder）
    ├── package-opencode-desktop.sh   # desktop 注入启动器并打 tar.gz + deb
    └── opencode-desktop-launcher.sh  # desktop 启动器（清 ELECTRON_RUN_AS_NODE，默认 X11 Ozone）
```

## 依赖

- 宿主 x86_64 Linux：`git`、`curl`、`python3`、`npm`、`patch`、`qemu-loongarch64`；打 `.deb` 需 `zstd` + `ar`（或 `dpkg-deb` + `fakeroot`）；desktop 另需 `unzip`（或 python3 zipfile）
- LoongArch64 glibc 2.38 sysroot（`SYSROOT`，供 `qemu -L` / 交叉链接）
- 交叉工具链：`loongarch64-linux-gnu-gcc/g++/ar`（可用 `CROSS_CC/CROSS_CXX/CROSS_AR` 指向包装脚本）
- Rust 工具链（rustup）：`rustup target add loongarch64-unknown-linux-gnu`；`process-daemon` 可用 `RUST_TOOLCHAIN` 指定带该 target 的工具链
- Zig 由脚本自动下载到 `work/deps`（0.15.2 / 0.16.0 / 0.17.1）
- `NODE_INCLUDE`（默认 `/usr/include/node`，编译 watcher.node 用）

## 用法

```sh
export SYSROOT=/path/to/glibc-2.38-sysroot
export NODE_INCLUDE=/usr/include/node
export CROSS_CC=/path/to/loongarch64-cross-gcc
export CROSS_CXX=/path/to/loongarch64-cross-g++
export CROSS_AR=/path/to/loongarch64-linux-gnu-ar

# 1.19.6
scripts/build-deps.sh
scripts/build-opencode.sh

# 2.5.1 + cli-rs
scripts/build-deps-251.sh        # opentui 0.9.13/0.9.15、ripgrep、bun-pty、fff、watcher
scripts/build-opencode-251.sh    # 含 process-daemon(opencode-pty)、Web UI、打包
scripts/build-cli-rs.sh          # 依赖上一步产出的 opencode 2.5.1 服务端

# 2.5.1 desktop（Electron；依赖上一步的 opencode 2.5.1 源码树与 cli/dist）
scripts/build-opencode-desktop.sh

scripts/check-glibc.sh 2.38 \
  work/deps/bun/bun work/deps/opentui-0.9.13/libopentui.so \
  work/deps/opentui-0.9.15/libopentui.so work/deps/bun-pty/librust_pty.so \
  work/deps/opencode-pty/opencode-pty work/deps/ripgrep/rg \
  work/deps/fff/libfff_c.so work/deps/parcel-watcher/watcher.node \
  work/opencode-2.5.1/packages/cli/dist/cli-linux-loong64/bin/* \
  work/cli-rs-target/loongarch64-unknown-linux-gnu/dist/opencode-native
```

可用环境变量：`WORK`、`DEPS`、`OUT`、`OC_VERSION`（默认 `2.5.1`）、`OC_SRC`、`CLI_RS_TAG`、`CLI_RS_VERSION`、`RUST_TOOLCHAIN`、`ELECTRON_VERSION`（默认 `43.7.7`）、`NODE_PTY_VERSION`（默认 `1.2.0-beta.12`）、`DEB_REVISION`、`DEB_DEPENDS`、`SKIP_PACKAGE=1` 等。

## 产物

```
work/out/
├── opencode/                                # 1.19.6
│   ├── opencode-linux-loong64.tar.gz
│   ├── opencode-linux-loong64-1.19.6.tgz
│   └── opencode-ai-1.19.6.tgz
├── opencode-2.5.1/
│   ├── opencode-linux-loong64.tar.gz        # wrapper + opencode.bin + 4 个 sidecar + 运行时库
│   ├── opencode-cli-linux-loong64-2.5.1.tgz # @opencode/cli-linux-loong64
│   ├── opencode-cli-2.5.1.tgz               # @opencode/cli（postinstall 复制全部 bin 文件并设 755）
│   ├── opencode_2.5.1-1_loong64.deb         # /opt/opencode + /usr/bin/opencode
│   └── SHA256SUMS
├── cli-rs/
│   ├── opencode-native-0.1.0-preview.6-loongarch64-unknown-linux-gnu.tar.gz
│   ├── opencode-native_0.1.0-preview.6-1_loong64.deb  # /opt/opencode-native + /usr/bin/opencode-native
│   └── SHA256SUMS                           # 含 opencode-native tar.gz/deb + 内置 opencode 2.5.1（wrapper/opencode.bin/sidecar/运行时库）+ opencode.version
└── opencode-desktop-2.5.1/
    ├── opencode-desktop-2.5.1-linux-loong64.tar.gz   # 解压即用（启动器 opencode-desktop + opencode-desktop.bin + Electron 资源）
    ├── opencode-desktop_2.5.1-1_loong64.deb         # 安装到 /opt/opencode-desktop，含 .desktop/图标/命令链接
    └── SHA256SUMS
```

## CLI / cli-rs .deb

- **`opencode`**（`opencode_2.5.1-1_loong64.deb`）：CLI（TUI）与内置 web UI 服务端（`opencode serve`）。安装到 `/opt/opencode`（wrapper、`opencode.bin`、4 个 sidecar、5 个运行时库），`/usr/bin/opencode -> /opt/opencode/opencode`；`Depends: libc6`，`Recommends: ca-certificates, xdg-utils`。
- **`opencode-native`**（`opencode-native_0.1.0-preview.6-1_loong64.deb`）：cli-rs Rust TUI 与内置 opencode 2.5.1 服务端。安装到 `/opt/opencode-native`（`opencode-native`、内置 `opencode`/`opencode.bin`、sidecar、运行时库、`opencode.version`），`/usr/bin/opencode-native -> /opt/opencode-native/opencode-native`；`Depends: libc6`，`Recommends: ca-certificates, xdg-utils`。与 `opencode` 包无文件冲突，可同时安装。
- 两个 deb 分别由 `build-opencode-251.sh`、`build-cli-rs.sh` 末尾自动调用 `make-opencode-cli-deb.sh` / `make-opencode-native-deb.sh` 生成（也可单独运行），并刷新对应 `SHA256SUMS`；`lib-deb.sh` 在有 `dpkg-deb` 时用 `dpkg-deb -Zzstd`，否则用 `ar` + `zstd` 手工组装（`DEB_DEPENDS` / `DEB_RECOMMENDS` 可覆盖）。

## 2.5.1 desktop（Electron）适配要点

参考 `dsh_desktop-loong64` 的 loong64 Electron 方案：

- **Electron 43.7.7 loong64**：来自 `darkyzhou/electron-loong64` 的预编译包 `electron-v43.7.7-linux-loong64.zip` 与对应 `node-v43.7.7-headers.tar.gz`（内嵌 Node 24；ELF 最高 GLIBC 2.38）。Electron 44+ 需要 glibc 2.42，不可用。
- **opencode-2.5.1-desktop-loong64.patch**
  - `script/utils.ts`：`CLI_BINARIES` 增加 `linux-loong64` 目标；`nativeTarget()` 识别 `loong64`；`copyCliToResources` 把 `cli-linux-loong64/bin/` 中除 wrapper 外的 companion（`opencode.bin`、`libopentui.so`、`libfff_c.so`、`librust_pty.so`、`parcel-watcher.node`、`libicu*.so.78`、`libstdc++.so.6`、`libgcc_s.so.1`）复制到 `resources/`（与 `opencode-cli` 同目录）。
  - `package.json`：`optionalDependencies` 增加 `@lydell/node-pty-linux-loong64`（electron-builder 只收集 `dependencies/optionalDependencies` 里的模块，否则 `asarUnpack` 找不到该包）。
  - `electron-builder.config.ts`：`asarUnpack` 增加 node-pty 平台包；`extraResources` 增加 `icons/**/*` 与全部 companion；`afterPack` 允许 loong64 架构，校验 `opencode.bin`、10 个 companion、`app.asar.unpacked/.../pty.node` 非空且 ELF 架构为 loong64；`linux.executableName` 为 `opencode-desktop`。
  - `src/main/service/desktop-cli.ts`：`installCli` 将 launcher 与全部存在的 companion 一起暂存到 `userData/cli/<version>-<arch>/`，全部就绪才复用旧 stage。
- **node-pty loong64**：`@lydell/node-pty` 1.2.0-beta.12 没有 loong64 预编译。脚本从 npm registry 取 `node-pty` 源码与 `node-addon-api` 7.1.1，用 Electron 43.7.7 的 Node 头文件交叉编译 `src/unix/pty.cc`（`-std=c++17 -DNAPI_VERSION=8 -DNAPI_CPP_EXCEPTIONS -static-libstdc++ -static-libgcc`）得到 `pty.node`，再生成 `@lydell/node-pty-linux-loong64` 平台包（`lib/` 复用 linux-x64 平台包的 JS，`prebuilds/linux-loong64/pty.node` 为交叉产物）。
- **builder-util 补丁**：`builder-util-26.15.3-loong64.patch` 在 `out/arch.js` 中给 `Arch` 枚举加 `loong64=5`，并让 `toLinuxArchString`、`getArchCliNames`、`archFromString` 支持 loong64。electron-builder CLI 没有 `--loong64` 旗标，脚本用 `--linux dir:loong64`（走 `archFromString`）+ `-c.electronDist=<解压的 Electron 目录> -c.electronVersion=43.7.7` + `ELECTRON_SKIP_BINARY_DOWNLOAD=1`；上游 `AppImage/deb/rpm` 目标依赖 fpm 且架构名不识别 loong64，因此改为对 `dir` 产物自行打包。
- **宿主机 bun 运行构建工具**：某些文件系统不允许 `copy_file_range`/utime，Node 的 `fs.copyFileSync` 会报 `EPERM`（electron-vite 复制 `_headers`、electron-builder 复制 `LICENSE` 时失败）；bun 的 copyFileSync 不受影响，因此 `copy-icons/copy-metainfo/copyBuiltCliToResources/electron-vite/electron-builder/verifyBundles` 均用 `$HOST_BUN` 直接执行。
- **启动器**：`opencode-desktop-launcher.sh` 参考 dsh：打包时把 Electron 二进制改名为 `opencode-desktop.bin`，启动器解析 `/usr/bin` 符号链接、清除 `ELECTRON_RUN_AS_NODE`、设置 `ELECTRON_OZONE_PLATFORM_HINT=x11` 并 `exec ... --ozone-platform=x11`（可用 `OPENCODE_DESKTOP_OZONE_PLATFORM=wayland` 覆盖）。
- **打包（package-opencode-desktop.sh）**：生成 `opencode-desktop-2.5.1-linux-loong64.tar.gz` 与 `opencode-desktop_2.5.1-1_loong64.deb`；deb 安装到 `/opt/opencode-desktop`，`/usr/bin/opencode-desktop` 符号链接、`ai.opencode.desktop.desktop`（及旧名 `opencode-desktop.desktop` NoDisplay）、hicolor 多尺寸图标、AppStream metainfo，`postinst` 将 `chrome-sandbox` 设为 setuid root；`Depends` 为 Electron 运行时依赖（可用 `DEB_DEPENDS=""` 清空）。宿主机没有 `dpkg-deb` 时用 `ar` + `zstd` 手工组装（dpkg 1.22 实机验证可识别）。

## 2.5.1 / cli-rs 适配要点

- **opencode-2.5.1-loong64.patch**
  - `packages/cli/script/build.ts`：新增 `linux/loong64` 目标；`libopentui.so`、`parcel-watcher.node`、`libfff_c.so`、`librust_pty.so` 作为 sidecar 放到可执行文件旁；OpenTUI/fff/bun-pty 通过 Bun 插件改写到 `dirname(process.execPath)`；不打包 iroh；loong64 关闭 minify/bytecode/splitting；`ws` 只导出 bun 1.4.0 内置模块已有的名字。
  - `script/native-arch.ts`：ELF machine `258 -> loong64`。
  - `packages/cli/script/opencode-pty.ts` / `ripgrep.ts`：接受 loong64 并允许用 `OPENCODE_PTY_BIN`、`OPENCODE_RG_BIN` 指定本地交叉产物。
  - `packages/cli/script/app-assets.ts`：允许直接复用宿主机 bun 预构建的 Web UI。
  - `packages/process-daemon/build.rs`：增加 `loongarch64-unknown-linux-gnu -> loongarch64-linux-gnu` 的 Zig target。
- **opentui 0.9.x**：Zig 0.17.1 的 `translate-c` 需定义 `__loongarch_grlen=64`，`ghosttyVtAvailable` 加入 `.loongarch64`（`patches/opentui-loong64.patch`）。
- **opencode-pty**：Ghostty 依赖 Zig 0.16.0；脚本预取 arocc / zigimg 到 Zig 缓存后由 cargo 交叉编译。
- **bun-pty**：`@lydell/node-pty` 的内部 PTY 由 bun-pty 的 `librust_pty.so` 提供，bun-pty 的 `portable-pty 0.8.1 -> nix 0.25.1` 需补 loongarch64 ioctl cfg。
- **cli-rs**：`opentui-sys` 0.9.15 的 `TARGETS` 加入 `loongarch64-unknown-linux-gnu`，链接本地交叉编译的 `libopentui.a`（Zig 0.17.1 + glibc 2.36）；产物与 opencode 2.5.1 服务端、sidecar 和 `opencode.version` 同目录打包。
- **运行时库与 wrapper**：Bun 1.4.0 本身只依赖 libc/ICU 78，但 `libicui18n.so.78` 需要 libstdc++ 的 `CXXABI_1.3.15`（GCC 14.1+）与 `GLIBCXX_3.4.30`（GCC 12.1+）以及 libgcc_s；Deepin 25 实机只有 ICU 74 / libstdc++ 0.32（GCC 13.2），因此把 sysroot（GCC 16.2）的 `libicui18n.so.78`、`libicuuc.so.78`、`libicudata.so.78`、`libstdc++.so.6`（6.0.36）、`libgcc_s.so.1` 随包附带到 `bin/`，由 `bin/opencode` wrapper 设置 `LD_LIBRARY_PATH=$DIR` 后 `exec opencode.bin`。构建侧唯一由 g++ 编译的 C++ 代码是 `parcel-watcher.node`（`-std=c++17`），其余 native 模块为 Rust 或 Zig；但配方固定使用 GCC 16.2 交叉工具链 + glibc 2.38 sysroot 以保持一致。
- **Bun JIT 规避**：Bun 1.4.0（loong64）的 JavaScriptCore JIT 在实机上编译一段时间后会破坏服务端认证判断（`serve` 就绪约 1 秒后所有合法 Basic 请求变成 401，TUI 因此报 `UnauthorizedError` / `Data migration failed`；关 JIT 则稳定）。wrapper 默认设置 `BUN_JSC_useJIT=0`（已设置时尊重外部值），opencode 2.5.1 与 cli-rs 均通过该 wrapper 启动服务端。

## 实机验证

在 Deepin 25（LoongArch64，GLIBC 2.38）实机验证通过：

- `opencode --version` → `opencode v2.5.1`；`debug agents --standalone` 正常返回 JSON。
- `opencode --standalone` TUI 正常渲染（Build 代理、未配置 provider 提示），无 401/4xx、无 `Data migration failed` 弹窗。
- `opencode-native --version` → `opencode-native v0.1.0-preview.6`；`--standalone` TUI 正常渲染，无认证错误，`session list --standalone` 正常退出。
- **CLI deb**：`opencode_2.5.1-1_loong64.deb` 的 `dpkg-deb -I/-c` 校验通过（`Architecture: loong64`、`/opt/opencode/*`、`/usr/bin/opencode`）；解包后经符号链接运行 `opencode --version` → `opencode v2.5.1`，`debug paths`、`--help` 正常。
- **cli-rs deb**：`opencode-native_0.1.0-preview.6-1_loong64.deb` 的 `dpkg-deb -I/-c` 校验通过；解包后经符号链接运行 `opencode-native --version` → `opencode-native v0.1.0-preview.6`，`--help` 正常。
- **desktop（Electron）**：在 Xvfb 1440x900 下分别验证了 `.deb` 解包后的 `/opt/opencode-desktop/opencode-desktop`（经 `/usr/bin` 符号链接启动）与 tar.gz 解压启动：主进程 `layers ready`、`main window visible`、`v2 CLI executable staged`（`cli/2.5.1-loong64`，10 个 companions）、`v2 CLI background service ready`（`2.5.1`，`http://127.0.0.1:49374`）；窗口渲染完整中文界面（会话标签、输入框、模型选择器、默认项目），图标正常加载。`dpkg-deb -I/-c` 校验通过（`Architecture: loong64`、4755 `chrome-sandbox`、desktop 入口/图标/command 链接）。已知无害日志：`Failed to initialize cpuinfo`、`APPIMAGE env is not defined`、首次启动的 `server thrashing detected`。
- 所有二进制与附带运行时库均满足 GLIBC ≤ 2.38。

## 参考资料

- https://github.com/phorcys/opencode-loong64
- https://github.com/phorcys/bun-loong64
- https://github.com/phorcys/opentui-loong64
- https://github.com/anomalyco/opencode
- https://github.com/darkyzhou/electron-loong64
- https://github.com/acdcGGE/dsh_desktop-loong64
- https://github.com/lydell/node-pty
- https://github.com/anomalyco/opentui
- https://github.com/oven-sh/bun
- https://github.com/dmtrKovalenko/fff
- https://github.com/parcel-bundler/watcher
- https://github.com/sursaone/bun-pty
- https://github.com/ghostty-org/ghostty
- https://github.com/BurntSushi/ripgrep
