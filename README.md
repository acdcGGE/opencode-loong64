# opencode-loong64

opencode 的 LoongArch64（loong64，glibc ≤ 2.38）构建配方：`1.19.6`、`2.5.1`（`@opencode/cli`）、`cli-rs`（`opencode-native 0.1.0-preview.6`）、`2.5.1` desktop（Electron 43.7.7）。仓库只含补丁、脚本与说明，不含源码和二进制。

发布包：<https://github.com/acdcGGE/opencode-loong64/releases>

## 目录

```
.
├── patches
│   ├── opencode-1.19.6-loong64.patch
│   ├── opencode-2.5.1-loong64.patch
│   ├── opencode-2.5.1-desktop-loong64.patch
│   ├── builder-util-26.15.3-loong64.patch   # electron-builder Arch 枚举加 loong64
│   ├── opentui-loong64.patch
│   ├── opentui-sys-0.9.15-loongarch64.patch
│   └── nix-0.25.1-loongarch64.patch
└── scripts
    ├── check-glibc.sh
    ├── fetch-bun.sh
    ├── build-deps.sh / build-deps-251.sh
    ├── build-opentui.sh / build-opentui-zig.sh
    ├── build-fff.sh / build-parcel-watcher.sh / build-ripgrep.sh
    ├── build-bun-pty-rust.sh / build-opencode-pty.sh
    ├── build-opencode.sh          # 1.19.6
    ├── build-opencode-251.sh      # 2.5.1 + deb
    ├── build-cli-rs.sh            # cli-rs + deb
    ├── build-opencode-desktop.sh  # desktop
    ├── package-opencode-desktop.sh
    ├── make-opencode-cli-deb.sh
    ├── make-opencode-native-deb.sh
    ├── lib-deb.sh                 # dpkg-deb 或 ar + zstd
    ├── opencode-wrapper.sh
    └── opencode-desktop-launcher.sh
```

## 依赖

```sh
# 宿主 x86_64：git curl python3 npm patch qemu-loongarch64 zstd ar unzip
# 交叉工具链：loongarch64-linux-gnu-gcc/g++/ar（可用包装脚本）
rustup target add loongarch64-unknown-linux-gnu
# Zig 0.15.2 / 0.16.0 / 0.17.1 由脚本下载到 $DEPS
```

## 构建

```sh
export WORK=/path/to/work DEPS=/path/to/deps OUT=/path/to/out
export SYSROOT=/path/to/glibc-2.38-sysroot NODE_INCLUDE=/usr/include/node
export CROSS_CC=/path/to/loongarch64-cross-gcc
export CROSS_CXX=/path/to/loongarch64-cross-g++
export CROSS_AR=/path/to/loongarch64-linux-gnu-ar

# 1.19.6
scripts/build-deps.sh
scripts/build-opencode.sh

# 2.5.1 + cli-rs
scripts/build-deps-251.sh
scripts/build-opencode-251.sh
scripts/build-cli-rs.sh

# desktop（依赖 2.5.1 源码树与 packages/cli/dist）
scripts/build-opencode-desktop.sh

# 校验 GLIBC
scripts/check-glibc.sh 2.38 \
  "$DEPS/bun/bun" "$DEPS/opentui-0.9.15/libopentui.so" \
  "$DEPS/bun-pty/librust_pty.so" "$DEPS/opencode-pty/opencode-pty" \
  "$DEPS/ripgrep/rg" "$DEPS/fff/libfff_c.so" "$DEPS/parcel-watcher/watcher.node" \
  "$WORK/opencode-2.5.1/packages/cli/dist/cli-linux-loong64/bin/"* \
  "$WORK/cli-rs-target/loongarch64-unknown-linux-gnu/dist/opencode-native"
```

环境变量：`WORK` `DEPS` `OUT` `OC_VERSION`（2.5.1） `OC_SRC` `CLI_RS_TAG` `CLI_RS_VERSION` `RUST_TOOLCHAIN` `ELECTRON_VERSION`（43.7.7） `NODE_PTY_VERSION`（1.2.0-beta.12） `HOST_BUN` `DEB_REVISION` `DEB_DEPENDS` `SKIP_PACKAGE=1`。

## 产物

```
$OUT/
├── opencode/                              # 1.19.6
│   ├── opencode-linux-loong64.tar.gz
│   ├── opencode-linux-loong64-1.19.6.tgz
│   └── opencode-ai-1.19.6.tgz
├── opencode-2.5.1/
│   ├── opencode-linux-loong64.tar.gz        # wrapper + opencode.bin + 4 sidecar + 5 运行时库
│   ├── opencode-cli-linux-loong64-2.5.1.tgz
│   ├── opencode-cli-2.5.1.tgz
│   ├── opencode_2.5.1-1_loong64.deb         # /opt/opencode + /usr/bin/opencode
│   └── SHA256SUMS
├── cli-rs/
│   ├── opencode-native-0.1.0-preview.6-loongarch64-unknown-linux-gnu.tar.gz
│   ├── opencode-native_0.1.0-preview.6-1_loong64.deb
│   └── SHA256SUMS
└── opencode-desktop-2.5.1/
    ├── opencode-desktop-2.5.1-linux-loong64.tar.gz
    ├── opencode-desktop_2.5.1-1_loong64.deb
    └── SHA256SUMS
```

安装与运行：

```sh
sudo dpkg -i opencode_2.5.1-1_loong64.deb                 # /usr/bin/opencode（含 Web UI 服务端）
sudo dpkg -i opencode-native_0.1.0-preview.6-1_loong64.deb # /usr/bin/opencode-native
sudo dpkg -i opencode-desktop_2.5.1-1_loong64.deb         # /usr/bin/opencode-desktop
opencode --version && opencode-native --version

# 便携版
mkdir opencode && tar -xzf opencode-linux-loong64.tar.gz -C opencode && ./opencode/opencode --version
tar -xzf opencode-desktop-2.5.1-linux-loong64.tar.gz && ./opencode-desktop-2.5.1-linux-loong64/opencode-desktop
```

## 适配要点

| 模块 | 要点 |
|---|---|
| 2.5.1 CLI | `build.ts` 增 `linux/loong64`；sidecar 放可执行文件旁并由 Bun 插件重写路径；不打包 iroh；`ws` 仅导出 bun 内置名；`native-arch.ts` ELF 258 → loong64；`process-daemon` 映射 loongarch64 Zig target |
| cli-rs | `opentui-sys` 增 `loongarch64-unknown-linux-gnu`，链接本地 `libopentui.a`；与 opencode 2.5.1 服务端、sidecar、`opencode.version` 同包 |
| opentui / PTY | Zig `translate-c` 定义 `__loongarch_grlen=64` + `ghosttyVt` 识别；opencode-pty 用 Ghostty(Zig 0.16.0)；bun-pty 的 `nix 0.25.1` 补 loongarch64 ioctl cfg |
| 运行时 | 随包附带 ICU 78、`libstdc++.so.6`（需 `CXXABI_1.3.15`，GCC ≥ 14.1）、`libgcc_s.so.1`；wrapper 设 `LD_LIBRARY_PATH` 并默认 `BUN_JSC_useJIT=0`（规避 loong64 JSC JIT 导致 401） |
| desktop | Electron 43.7.7（44+ 需 glibc 2.42 不可用）；补丁改 CLI target/companions、`optionalDependencies` 加 `@lydell/node-pty-linux-loong64`、`afterPack` 校验 ELF、`installCli` 暂存 10 个 companion；`node-pty` 1.2.0-beta.12 用 Electron Node 头文件交叉编译 `pty.node`；`builder-util` 补丁后用 `--linux dir:loong64`，宿主用 `$HOST_BUN` 跑 electron-vite/electron-builder 规避 Node `copyFileSync` EPERM |
| desktop 启动 | 二进制改名 `opencode-desktop.bin`，启动器解析符号链接、清 `ELECTRON_RUN_AS_NODE`、默认 `--ozone-platform=x11`（`OPENCODE_DESKTOP_OZONE_PLATFORM=wayland` 覆盖）；deb 含 `.desktop`、hicolor 图标、metainfo，`chrome-sandbox` 4755 |
| .deb | `lib-deb.sh` 优先 `dpkg-deb -Zzstd`，否则 `ar` + `zstd`；`opencode` 与 `opencode-native` 无文件冲突；两者 `Depends: libc6`、`Recommends: ca-certificates, xdg-utils` |

## 实机验证

Deepin 25（loongarch64，GLIBC 2.38）：

```sh
opencode --version                # opencode v2.5.1
opencode-native --version         # opencode-native v0.1.0-preview.6
opencode --standalone             # TUI 正常，无 401 / Data migration failed
opencode-native --standalone      # TUI 正常
dpkg-deb -I/-c opencode_2.5.1-1_loong64.deb
dpkg-deb -I/-c opencode-native_0.1.0-preview.6-1_loong64.deb
dpkg-deb -I/-c opencode-desktop_2.5.1-1_loong64.deb
xvfb-run -s "-screen 0 1440x900x24" /opt/opencode-desktop/opencode-desktop
```

- CLI / cli-rs deb 解包后经符号链接运行 `--version`、`--help`、`debug paths` 正常。
- desktop（Xvfb 1440x900，deb 符号链接与 tar.gz 两种方式）：`layers ready`、`main window visible`、`v2 CLI executable staged`（10 companions）、`v2 CLI background service ready`（2.5.1，`127.0.0.1:49374`）；完整中文 UI 与图标正常。无害日志：`Failed to initialize cpuinfo`、`APPIMAGE env is not defined`、首次 `server thrashing detected`。
- 所有 ELF（含 Electron、`pty.node`、sidecar、运行时库）GLIBC ≤ 2.38。

## 参考

- <https://github.com/phorcys/opencode-loong64>
- <https://github.com/phorcys/bun-loong64>
- <https://github.com/phorcys/opentui-loong64>
- <https://github.com/anomalyco/opencode>
- <https://github.com/darkyzhou/electron-loong64>
- <https://github.com/acdcGGE/dsh_desktop-loong64>
- <https://github.com/lydell/node-pty>
- <https://github.com/anomalyco/opentui>
- <https://github.com/oven-sh/bun>
- <https://github.com/dmtrKovalenko/fff>
- <https://github.com/parcel-bundler/watcher>
- <https://github.com/sursaone/bun-pty>
- <https://github.com/ghostty-org/ghostty>
- <https://github.com/BurntSushi/ripgrep>
