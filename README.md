# VODKA · DualSense PS5 Parity（PR #544）独立补丁包

## 先说结论：它做不成 "独立 mod"

PR #544 不是 `.asi` / `.dll` 插件，而是直接改 VODKA 核心源码的功能：

- 新增 `crates/larp-hle/src/modules/gameinput/dualsense/`（HD 触觉、蓝牙触觉、扬声器、自适应扳机增强、自适应限速器、R2 70% 卡点、灯条、触摸板地图、监测等，约 5000 行）
- 修改 `gameinput.rs`、`sdl.rs`、`playstation.rs`、`ps5_trigger.rs`、`touchpad.rs`、`larp-loader/detour.rs`、`apps/larp/run.rs` 等核心模块
- 修改起动器（Tauri）的配置、环境变量、界面和 13 种语言文案

一共 **52 个文件、+6511 / −73 行**，最终编译进 `vodka.exe` 和 `vodka-launcher.exe`。所以没法做成 "丢进 mods 文件夹就能用" 的插件；能"单独带走"的形式只有：**保存成补丁 → 每次新版源代码上重新打补丁 → 重新编译**。

本包已经把这件事做成可重复的流程。

## 包里有什么

| 文件 | 用途 |
|---|---|
| `patches/dualsense-ps5-parity-v0.9.1.patch` | **最新主力补丁（v0.9.1）**。已适配官方 v0.9.1 源码，解决 10 个文件 13 处冲突，可干净 `git apply`。 |
| `patches/dualsense-ps5-parity-v0.9.0.patch` | 适配官方 v0.9.0 的补丁（解决 9 个文件 9 处冲突）。 |
| `patches/dualsense-ps5-parity-pr544.patch` | GitHub 原版 PR #544 diff（用于对照或给后续版本重做适配）。 |
| `fix-shader-hash.ps1` | 云编译辅助脚本：runner 的 DXC 版本与上游不同时，自动把 `SHADER_PACK_SHA256` 改成实际编译结果的哈希并重编 launcher（上游打包脚本否则会拒绝打包）。 |
| `.github/workflows/ds-parity-build.yml` | GitHub Actions 自动云编译：每天检查上游新版 → 打补丁 → 编译 → 发布到 Releases（标签 `ds-parity-<版本>`）。 |

### 各版本补丁与验证

| 上游版本 | 需解决的冲突 | 验证 | 补丁 SHA-256 |
|---|---|---|---|
| **v0.9.1（最新）** | 10 个文件、13 个 hunk：`README.md`(2)、`sdl.rs`(3：文档注释、`sdl()` 里 PS 手柄 hint/STARTED、`Thread.effect_refused` 字段)、`detour.rs`(1：`jump_site` 函数)、`lib.rs`、`manifest.rs`、`process/tests_contract.rs`、`src-tauri/tests_contract.rs`、`ja.ts`、`sections.ts`、`render.ts` | `git apply` 干净；起动器 `pnpm test` **441 项全部通过**；`tsc --noEmit` 通过 | `56dad708b7fc09011157ceccb60117717a93094aa71d9a488fc578c22dab3213` |
| v0.9.0 | 9 个文件、9 个 hunk（多出来的 `detour.rs` 在 v0.9.0 里可自动打上） | `git apply` 干净；`pnpm test` **399 项全部通过**；`tsc --noEmit` 通过 | 见补丁文件 |

说明：本机是 Linux，没有 Windows Rust 构建环境，Rust 端未实际链接编译；冲突处逐行对照过 PR 原意，起动器的 TS 端已跑真实测试。若云端构建报 Rust 错误，请把日志发我。

## 方式一：最省事 —— 出新版把版本号发我

VODKA 每发一个新版本（比如 `v0.10.0`），把版本号发给我。我会：

1. 拉上游新源码，把 PR #544 重新打上去；
2. 解决新版带来的冲突（如果上游改了 `sdl.rs` / `gameinput.rs` / `render.ts` 等文件，就会冲突）；
3. 跑起动器测试，生成新的 `dualsense-ps5-parity-vX.Y.Z.patch` 给你。

## 方式二：GitHub Actions 云编译（不用装编译环境，自动跟更新）

前提：一个 GitHub 账号。公开仓库的 Actions 免费；私有仓库会消耗每月免费分钟数（一次构建约 30–60 分钟）。

> 注意：上游 `github.com/skuza-oss/vodka` 和之前的云编译仓库现在都返回 451（GitHub 上不可用），所以工作流已改为从镜像 `https://git.gtahub.st/skuza/vodka.git` 拉源码（失败时回退 GitHub）。

1. GitHub 新建一个仓库（例如 `vodka-parity-build`）。
2. 把本文件夹内容原样上传进去（**必须保留** `.github/workflows/ds-parity-build.yml` 的目录结构，以及 `patches/`、`fix-shader-hash.ps1`）。
3. 仓库 **Settings → Actions → General → Workflow permissions** 选 **Read and write permissions** → Save（发布 Release 需要）。
4. 打开 **Actions** 页，启用工作流；点 **Build VODKA + DualSense PS5 Parity → Run workflow**，`tag` 留空直接运行。
5. 等它跑完，到 **Releases** 页下载 `ds-parity-v0.9.1` 里的 `vodka-win64.zip`（同时有 `SHA256SUMS.txt`）。工作流会按 tag 自动选 `patches/dualsense-ps5-parity-<tag>.patch`，没有对应补丁时退回用 PR 原版 diff。
6. 之后它每天北京时间约 04:00 自动检查上游稳定版：出新版 → 自动打补丁、编译、发布 `ds-parity-<新版本>`。
   - 若 Releases 里没出现新版本、Actions 里是红色 ❌：多半是新版源码和补丁冲突了，失败日志在 "Clone upstream at tag and apply the DualSense parity patch" 那一步。把新版本号发我，我重做适配补丁后你替换 `patches/` 再跑即可。

## 方式三：Windows 本机自己编译

需要：Rust（`rust-toolchain.toml` 会指定 1.98.1）、Node 24 + pnpm 11、Windows SDK（带 `dxc.exe`）、Git。

```powershell
# 1. 拉官方 v0.9.1 源码（github.com 上的 skuza-oss/vodka 目前 451 不可用，用 GTAHub 镜像）
git clone --depth 1 --branch v0.9.1 https://git.gtahub.st/skuza/vodka.git vodka
cd vodka

# 2. 打补丁
git apply --check ..\patches\dualsense-ps5-parity-v0.9.1.patch
git apply ..\patches\dualsense-ps5-parity-v0.9.1.patch
git add -A
git commit -m "Apply DualSense PS5 Parity (PR #544)"

# 3. 上游官方打包脚本（会先装 pnpm 依赖、编起动器 UI、编 vodka.exe 和 launcher）
pwsh -NoProfile -File .\scripts\build-release.ps1 -SkipInstaller

# 4a. 若成功：产物在 dist\vodka-win64.zip
# 4b. 若报 SHADER_PACK_SHA256 不一致（本机 DXC 与上游不同）：
pwsh -NoProfile -File ..\fix-shader-hash.ps1 -RepoRoot .
pwsh -NoProfile -File .\scripts\build-release.ps1 -SkipInstaller -SkipBuild -AllowDirty -SkipManifestCheck
```

## 装到游戏里

1. 先备份 VODKA 目录里的 `vodka.exe`、`vodka-launcher.exe`、`shader-replace\`。
2. 解压 `vodka-win64.zip`，把同名文件/文件夹覆盖进 VODKA 目录；**保留** `data`、`cache`、`dlss`、`streamline`、`mfg`、`mods` 和配置文件。
3. 首次启动会做一次着色器更新（从 0.8.1 升级上来时）。

PR #544 带来的内容与用法：

- 修复 DualSense 触觉通道（HD haptics，触觉增益 +20 dB）；自适应扳机增强、自适应限速器、R2 70% 卡点；手柄扬声器（电话 / 警用电台）、灯条（警车红蓝闪）、触摸板地图、PS5 按键图标。
- 需要 `vodka.exe` 旁有 **SDL3.dll**（启动器"系统 → 运行时"里装），手柄 PlayStation 输入用 **自动 (Auto)** 或 **SDL**（选 Native 会走旧的手柄读取，不触发这套 PS5 行为）。
- 启动器新增 **Controller Speaker（手柄扬声器）**、**Police Radio on Controller（警用电台走手柄）** 两个开关；原有 扳机强度 / 自适应扳机 / 触觉反馈 / 灯条 继续生效。
- 环境变量：`LARP_DS_SPEED_LIMITER=0` 关限速器、`LARP_DS_BT_HAPTICS=0` 蓝牙下退回普通震动、`LARP_DS_POLICE_RADIO=1` 不经启动器直接开警用电台、`LARP_DS_LOG=1` 输出手柄日志。
- 连接方式：按 PR 自带说明，USB 下触觉和扬声器走手柄自己的音频设备（Windows 声音设置里保留 "Speakers (DualSense Wireless Controller)" 启用、未静音、音量 100%，系统默认输出仍设为你的音箱/耳机）；蓝牙下触觉直接写进手柄报告，不需要额外软件。手柄扬声器仅 USB 可用。