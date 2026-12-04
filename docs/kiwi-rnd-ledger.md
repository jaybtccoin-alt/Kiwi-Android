# Kiwi T0–T4 研发记录

## 2026-12-04 · 基线与构建

- 远端 `kiwi/v1` 为 `3b082845735bbc69e95130c16d6584a2376868e7`，其中 `AGENTS.md` 的 blob 为 `c46f6ed4da8a7d5e3ee2f0f6d93f6bbd5305c4b3`。该提交用作独立测量工作的基线。指定的 `7ef2caf` 未出现在完整克隆的对象库中，GitHub 提交查询也返回 422。原提交备份和对应 PR 待取得原工作区、提交包或可访问的完整提交。
- 本地 Java 为 21，缺少 Android SDK、模拟器和 `/dev/kvm`。Gradle 默认缓存目录不可写。将 `GRADLE_USER_HOME` 指向工作区后，Gradle 8.13 wrapper 下载仍返回连接被拒绝。构建未进入编译阶段，本地 APK、测试结果及运行指标均未生成。
- 既往 CI 报告对应早期版本，当前工作以新执行的结果作为验收依据。

## T0 · 模拟器回归入口

PR 工作流使用 Ubuntu 24.04、JDK 17、Android SDK 36 和 x86_64 Google APIs 模拟器。启动前验证 KVM，测试时关闭模拟器 Wi-Fi 和移动数据，使用已有本地元数据、磁盘恢复、加载提示及手势测试。直播用例保持关闭，已有 `Assume` 跳过项会体现在报告中。上传 XML、HTML、构建信息和环境清单。首个 CI [47356139842](https://github.com/jaybtccoin-alt/Kiwi-Android/actions/runs/47356139842) 完成 SDK 安装、KVM 检查和模拟器启动。清单采集阶段退出 127，测试未开始。第二轮 [47356731481](https://github.com/jaybtccoin-alt/Kiwi-Android/actions/runs/47356731481) 同样成功启动模拟器，明确定位到单独执行 `emulator -version` 时缺少 `libpulse.so.0`。改为从已安装包的 `source.properties` 读取 SDK 与模拟器版本，避免再次启动 QEMU 来采集版本。

当前范围是功能回归。两段无声纯色合成 H.264 视频用于单队列冒烟测试，验证至少渲染一帧、自动切到第二条素材并正常结束。该测试直接使用 Media3，应用 UI 生命周期由现有组件回归覆盖。首帧、切集和内存性能实验仍需原始样本记录及可比较的 baseline/candidate。后续测量应分别记录进程冷启动、应用状态保留的热启动、模拟器系统镜像与版本、依赖解析版本、fixture SHA-256、运行次数及 CPU/GPU 配置。分别输出每次读数、样本数、中位数和离散度。样本量充足时再报告 P95。

## T1 · 源码审计与候选结论

| 候选 | 可核实的代码与版本 | 结论和验证 |
| --- | --- | --- |
| A · 单 ExoPlayer 队列 | 上游 GPL-3.0 `cf3fe7c79f71e083f9d66c5d5826d72c7553fa9c` 和当前基线的 `VideoPlayer.kt` 均使用 Media3 1.8.0 及 3 秒队列预加载。当前播放与排队各持有一个资源槽，释放会先取消读操作并使回调失效。 | 保留作基线。验证快速切集时旧回调失效、资源释放、首帧与内存。无新增依赖。 |
| B · 独立播放器适配层 | MIT 参考 `3e32cb07becf161a947e4702868a8767eacfd7e8` 的 `model/Player.kt` 有可替换的 `Video` 接口、计时推进与提前准备，`playback/ExoVideo.kt` 使用 ExoPlayer 包装，版本目录显示 Media3 1.11.1。审阅的两个路径没有使用 `DefaultPreloadManager`。 | 可用测试替身研究生命周期边界。独立实现前先验证停止、暂停、销毁期间回调与释放的顺序，暂缓引入架构层。复制 MIT 代码须保留原许可和版权声明。 |
| C · DefaultPreloadManager | Media3 1.8.0 源码 `b7bbc6e2bc3e45ff3ed99884c114c50f03bba5c9` 的 `DefaultPreloadManager.java` 支持同一 builder 构建播放器和管理器，共享带宽、加载控制和预加载线程；管理器单独拥有轨道选择器和异步清理。 | 可以在现有依赖中隔离实验。先验证 `add/invalidate/getMediaSource`、选择器和关闭顺序，再与 A 比较。 |
| D · 双播放器交接 | `xycvip/hongguoTV` HEAD `efd1814ecae9912b15db8e4370634ca3027fac58`。 | GPL-3.0。核实 `PlayerSession.kt` 持有 standby ExoPlayer 和切换时的重叠实例。双解码器数量、峰值内存和回收成本优先，暂缓。 |
| 补充参考 | `fyworld/hongguoTV` `4473e0b4ad921bddd49822c4335a3ab04762f7b1`，`Sxuan-Coder/open-apex-drama` `c304a719ef833e3389f569b5e3acae17d416a6bd`，`jycao2/hongguoTV` `81ea42f99c708a1f77849b1a2fcbdeed269e9db7`。 | fyworld 的 GPL-3.0 项目拆分 core/app 并有独立核心测试。AGPL-3.0 的 Sxuan-Coder 在 `sdk_repositories.dart` 使用并行探测和有界 TTL 缓存，记录思路即可。GPL-3.0 的 jycao2 有 `FocusGrid.kt` 及对应测试，留待 TV 阶段。均未导入源码。 |

## T2 · 首页刷新与依赖实验

`HongguoViewModel.requestHome` 在刷新时以空 `FeedState` 开始，通过 `homeVersion`、协程取消和 owner 对比阻止旧响应覆盖当前页面。`GuessFeedPager` 已将磁盘历史的读取和写入放到 `Dispatchers.IO`，并只继承相同 owner 的内存 ID。保留同 feed 同 owner 的可见数据是可测假设。测试应覆盖切换 feed 或 owner、过期请求、同 owner 刷新失败和重试，还要独立比较可见内容等待时间与列表重组。暂未更改生产逻辑。保留旧列表还会影响沉浸模式的预取和错误重试入口，须验证后再启用。已对照 [Media3 1.11.1 官方说明](https://developer.android.com/jetpack/androidx/releases/media3#1.11.1) 和官方 AAR，minCompileSdk 为 36，版本系列 minSdk 为 24，符合当前应用 compileSdk 36、minSdk 26。发布说明包含预热及 seek 修复。仍需独立编译、APK 体积对照、验证已调用的非稳定 API 及回归通过。

## T3–T4 · 实验与验收

先运行 A 的合成媒体基线，保留原始数据，再分别比较 B/C。D 的启动条件是来源核实及双解码器预算。使用相同素材重复测量缓冲、首帧和切集，并记录内存、快速导航及销毁结果。当前没有候选有足够运行证据进入生产，也没有真机测量。此批基础设施的回滚是还原工作流与脚本提交，应用源码无需回滚。

### 合成媒体可复现参数

本地用 FFmpeg 7.1.5 生成，H.264 Constrained Baseline，160×96，15 fps，1 秒。两段均通过 FFprobe 核查和 FFmpeg 解码。原始文件随测试 APK 打包，生产 APK 不含这些文件。

```bash
for color in blue red; do
  ffmpeg -f lavfi -i "color=${color}:s=160x96:r=15:d=1" \
    -an -c:v libx264 -profile:v baseline -pix_fmt yuv420p -threads 1 \
    -flags +bitexact -fflags +bitexact -movflags +faststart \
    "app/src/androidTest/assets/kiwi/$color.mp4"
done
```

- blue SHA-256 `eb761072ec147598b35f09a24f1fd7e79d252740c72c2eb5d02d9b634fbf53a5`
- red SHA-256 `18189c5ebb977e5e47feed0d0ccf4b6dc92aec74e59983e5fba215707e54837a`

Media3 1.11.1 版本变更已保存在独立实验分支 `rnd/kiwi-media3-1.11.1`（`009b514`），待完成与 1.8.0 的相同环境对照。
