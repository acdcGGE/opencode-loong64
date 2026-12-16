# opencode-loong64

opencode `1.19.6` 的 LoongArch64 构建配方（仅补丁、脚本与说明，不含上游源码和二进制）。

## 目录

```
.
├── README.md
├── patches
│   └── opencode-1.19.6-loong64.patch   # 5 个文件的 LoongArch64 适配补丁
└── scripts
    ├── check-glibc.sh                  # 校验 ELF 的 GLIBC 需求上限
    ├── fetch-bun.sh                    # 获取 phorcys/bun-loong64 预编译 bun
    ├── build-opentui.sh                # Zig 交叉编译 libopentui.so
    ├── build-fff.sh                    # Rust 交叉编译 libfff_c.so
    ├── build-parcel-watcher.sh         # g++ 交叉编译 watcher.node
    ├── build-deps.sh                   # 依次准备上述全部原生依赖
    └── build-opencode.sh               # 应用补丁、构建 Web UI、编译二进制并打包
```

## 依赖

- 宿主为 x86_64 Linux，具备 `git`、`curl`、`python3`、`npm`（或兼容 `npm pack`）
- `qemu-loongarch64`，以及 LoongArch64 glibc 2.38 sysroot（用于 `qemu -L`）
- 交叉工具链：`loongarch64-linux-gnu-gcc/g++/ar`（需链接 glibc 2.38 sysroot，可用 `CROSS_CC/CROSS_CXX/CROSS_AR` 指向包装脚本）
- Node 头文件（`NODE_INCLUDE`，默认 `/usr/include/node`）
- Rust 工具链（`rustup target add loongarch64-unknown-linux-gnu`，脚本会尝试安装）
- 系统包：`zig` 由脚本下载到 `work/deps/zig`，无需系统安装

## 用法

```sh
export SYSROOT=/path/to/glibc-2.38-sysroot
export NODE_INCLUDE=/usr/include/node
export CROSS_CC=/path/to/loongarch64-cross-gcc
export CROSS_CXX=/path/to/loongarch64-cross-g++
export CROSS_AR=/path/to/loongarch64-linux-gnu-ar

scripts/build-deps.sh        # 生成 work/deps/{bun,bun-host,zig,opentui,fff,parcel-watcher}
scripts/build-opencode.sh    # 生成 work/out/{opencode-linux-loong64.tar.gz,*.tgz,SHA256SUMS}

scripts/check-glibc.sh 2.38 work/deps/bun/bun work/deps/opentui/libopentui.so \
  work/deps/fff/libfff_c.so work/deps/parcel-watcher/watcher.node \
  work/opencode/packages/opencode/dist/opencode-linux-loong64/bin/*
```

可用环境变量：`WORK`（默认 `./work`）、`DEPS`（默认 `$WORK/deps`）、`OUT`（默认 `$WORK/out`）、`OC_VERSION`（默认 `1.19.6`）。

## 补丁内容

- `packages/opencode/script/build.ts`：新增 `linux/loong64` 目标，打包 `libopentui.so` / `parcel-watcher.node` / `libfff_c.so` 三个 sidecar，重写 OpenTUI 与 fff 的原生库加载路径，loong64 关闭压缩与代码分割，修复 isolated install 下的 babel preset 路径
- `packages/opencode/script/postinstall.mjs`：安装 npm 包时一并复制 `bin/` 下的 sidecar
- `packages/core/src/filesystem/watcher.ts`：loong64 从可执行文件旁加载 `parcel-watcher.node`
- `packages/opencode/src/index.ts`：预先加载 `@opentui/core`
- `package.json`：`packageManager` 固定 `bun@1.4.0`

## 产物

- `work/out/opencode-linux-loong64.tar.gz`：独立目录包（`opencode` + 3 个 sidecar）
- `work/out/opencode-linux-loong64-1.19.6.tgz`：npm 平台包
- `work/out/opencode-ai-1.19.6.tgz`：npm 安装器包
- `work/out/SHA256SUMS`

## 参考资料

- https://github.com/phorcys/opencode-loong64
- https://github.com/phorcys/bun-loong64
- https://github.com/phorcys/opentui-loong64
- https://github.com/dmtrKovalenko/fff
- https://github.com/parcel-bundler/watcher
- https://github.com/anomalyco/opencode
- https://github.com/oven-sh/bun
