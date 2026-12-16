# opencode-loong64

opencode 的 LoongArch64（loong64，glibc ≤ 2.38）构建配方：包含 `1.19.6`、`2.5.1`（`@opencode/cli` 新结构）以及 `cli-rs`（`opencode-native`，`cli-rs-v0.1.0-preview.6`）。仓库只含补丁、脚本与说明，不含上游源码和二进制。

## 目录

```
.
├── README.md
├── patches
│   ├── opencode-1.19.6-loong64.patch          # 1.19.6 适配
│   ├── opencode-2.5.1-loong64.patch           # 2.5.1 适配（cli/process-daemon/ws/架构校验）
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
    ├── build-opencode-251.sh         # 2.5.1 构建 + 打包
    └── build-cli-rs.sh               # cli-rs 构建 + 打包
```

## 依赖

- 宿主 x86_64 Linux：`git`、`curl`、`python3`、`npm`、`patch`、`qemu-loongarch64`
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

scripts/check-glibc.sh 2.38 \
  work/deps/bun/bun work/deps/opentui-0.9.13/libopentui.so \
  work/deps/opentui-0.9.15/libopentui.so work/deps/bun-pty/librust_pty.so \
  work/deps/opencode-pty/opencode-pty work/deps/ripgrep/rg \
  work/deps/fff/libfff_c.so work/deps/parcel-watcher/watcher.node \
  work/opencode-2.5.1/packages/cli/dist/cli-linux-loong64/bin/* \
  work/cli-rs-target/loongarch64-unknown-linux-gnu/dist/opencode-native
```

可用环境变量：`WORK`、`DEPS`、`OUT`、`OC_VERSION`（默认 `2.5.1`）、`OC_SRC`、`CLI_RS_TAG`、`CLI_RS_VERSION`、`RUST_TOOLCHAIN` 等。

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
│   └── opencode-cli-2.5.1.tgz               # @opencode/cli（postinstall 复制全部 bin 文件并设 755）
└── cli-rs/
    ├── opencode-native-0.1.0-preview.6-loongarch64-unknown-linux-gnu.tar.gz
    └── SHA256SUMS                           # 含 opencode-native + opencode 2.5.1（wrapper/opencode.bin/sidecar/运行时库）+ opencode.version
```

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
- 所有二进制与附带运行时库均满足 GLIBC ≤ 2.38。

## 参考资料

- https://github.com/phorcys/opencode-loong64
- https://github.com/phorcys/bun-loong64
- https://github.com/phorcys/opentui-loong64
- https://github.com/anomalyco/opencode
- https://github.com/anomalyco/opentui
- https://github.com/oven-sh/bun
- https://github.com/dmtrKovalenko/fff
- https://github.com/parcel-bundler/watcher
- https://github.com/sursaone/bun-pty
- https://github.com/ghostty-org/ghostty
- https://github.com/BurntSushi/ripgrep
