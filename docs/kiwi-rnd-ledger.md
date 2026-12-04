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

`HongguoViewModel.requestHome` 在刷新时以空 `FeedState` 开始，通过 `homeVersion`、协程取消和 owner 对比阻止旧响应覆盖当前页面。`GuessFeedPager` 已将磁盘历史的读取和写入放到 `Dispatchers.IO`，并只继承相同 owner 的内存 ID。保留同 feed 同 owner 的可见数据是可测假设。测试应覆盖切换 feed 或 owner、过期请求、同 owner 刷新失败和重试，还要独立比较可见内容等待时间与列表重组。暂未更改生产逻辑。保留旧列表还会影响沉浸模式的预取和错误重试入口，须验证后再启用。已对照 [Media3 1.11.1 官方说明](https://developer.android.com/jetpack/androidx/releases/media3#1.11.1) 和官方 AAR，核查的 common、datasource、exoplayer 和 ui 四个 AAR 的 minCompileSdk 为 36、manifest minSdkVersion 为 23，符合应用的 compileSdk 36、minSdk 26。发布说明包含预热及 seek 修复。仍需独立编译、APK 体积对照、验证已调用的非稳定 API 及回归通过。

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

### 基线报告与真机额度

- [CI 47357244597](https://github.com/jaybtccoin-alt/Kiwi-Android/actions/runs/47357244597) 源码 `e80be9a`，Media3 1.8.0，JDK 17.0.21.1，Gradle 8.13，Android 36 Google APIs 镜像修订 7，模拟器 37.3.10，1080×2400、420 dpi，冷启动模拟器，关闭网络。单元测试 597 通过，0 失败、0 跳过。设备测试 31 通过，0 失败、1 跳过。跳过项为显式禁用的匿名在线漫画请求。合成媒体首帧及自动切集通过。调试 APK 27,309,254 字节。[XML、HTML 和清单](https://github.com/jaybtccoin-alt/Kiwi-Android/actions/runs/47357244597/artifacts/15852463421)
- 冷、暖启动采样脚本只允许在一次性模拟器运行，先清空调试应用数据，保持飞行模式，并记录 `am start -W` 原始输出及暖启动前后的 PID。首次初始化样本丢弃。仅确认 Android 报告的实际状态后才归类。首个 Activity 展示时间不能代表首页内容加载或真机性能。
- [Firebase Test Lab Spark 额度](https://firebase.google.com/docs/test-lab/usage-quotas-pricing) 每天最多 5 次物理设备和 10 次虚拟设备测试。当前会话没有可使用的 Firebase 项目或云真机连接，未创建项目、绑定账单或运行真机任务。

### T2 · 缓存键分配实验

在独立分支 `rnd/kiwi-recommendation-key` 的 `b6d1bfb` 复用现有小写十六进制编码，保留 SHA-256、UTF-8、历史键映射和写入语义。增加旧磁盘文件兼容用例，用固定数据验证旧 owner 读写、其他 owner 隔离及重启恢复。独立 JUnit 验证 4 项全通过。

本地 Temurin 17.0.21.1 和 Kotlin 2.0.21 用 35 个合成 owner，两个版本均预热 10,000 次，然后交替顺序运行 9 组，每组 10,000 次。两者校验值一致。JVM 线程分配中位数从每次 19,112 字节到 624 字节，耗时中位数从 17.270 微秒到 0.359 微秒。基线耗时范围 9.385–45.713 微秒，候选 0.269–0.792 微秒。这只测缓存键计算，未包含磁盘 I/O，也没有测 Android 首页耗时。

### 本地构建复核

在工作区安装 Temurin 17、Android SDK 36、Build Tools 35.0.0/36.0.0 和 Gradle 8.13，使用工作区缓存和现有代理 CA。恢复编译环境后，本地基线一并通过 `testDebugUnitTest`、`assembleDebug`、`assembleDebugAndroidTest`。实际模拟器执行使用 GitHub CI。

### 独立分支与回滚点

| 试验 | 分支与运行 | 回滚或复核 |
| --- | --- | --- |
| 基线与启动采样 | [rnd/kiwi-t0-t4](https://github.com/jaybtccoin-alt/Kiwi-Android/tree/rnd/kiwi-t0-t4) · [启动采样 CI](https://github.com/jaybtccoin-alt/Kiwi-Android/actions/runs/47358384472) | 回滚 `4e25741` 可单独移除启动采样。基线生产源码为 `3b08284`。 |
| Media3 升级 | [rnd/kiwi-media3-1.11.1](https://github.com/jaybtccoin-alt/Kiwi-Android/tree/rnd/kiwi-media3-1.11.1) · [CI](https://github.com/jaybtccoin-alt/Kiwi-Android/actions/runs/47357812379) | 四个 AAR 总下载体积 2,714,233 → 2,853,474 字节，未含其余传递依赖。javap 核查了队列预加载、帧监听和 PlayerView 主要方法签名。CI 首次下载 Maven 依赖收到 HTTP 429，已提交一次重试。回滚点 `009b514`。 |
| 队列 A/C | [rnd/kiwi-managed-preload](https://github.com/jaybtccoin-alt/Kiwi-Android/tree/rnd/kiwi-managed-preload) · [CI](https://github.com/jaybtccoin-alt/Kiwi-Android/actions/runs/47357810077) | 同一模拟器、两种策略各 5 组，交替顺序。统计 prepare 到首帧、prepare 到自动切集事件以及首帧后进入缓冲的次数。切集事件时刻不能代替第二段的实际首帧。试验代码位于测试 APK。 |
| 缓存键 | [rnd/kiwi-recommendation-key](https://github.com/jaybtccoin-alt/Kiwi-Android/tree/rnd/kiwi-recommendation-key) · [CI](https://github.com/jaybtccoin-alt/Kiwi-Android/actions/runs/47358999249) | 生产变更和兼容性测试同在 `b6d1bfb`，独立回滚该提交即可。 |

### A/C 结果与决定

[CI 47357810077](https://github.com/jaybtccoin-alt/Kiwi-Android/actions/runs/47357810077) 单元 597 通过，模拟器 31 通过、1 跳过，0 失败。两种队列均完成本地视频和自动切集，各 5 次。每次观察到的再缓冲事件均为 0。A 的首帧中位数为 46.77 ms，范围 34.93–453.28 ms。C 的首帧中位数为 50.15 ms，范围 43.35–54.39 ms。A 碰到本进程首次初始化，第一条样本不能用作两种队列的冷启动比较。小样本、低码率素材和事件起点限制了结论，未计算 P95。

本轮保留生产 A。C 存为测试原型，当前数据未显示可复现收益。B 缺少已定位的生命周期瓶颈，D 缺少双解码器、峰值内存和受限设备预算证据，暂不进入生产架构实验。真实第二段首帧、帧时序、解码器峰值及快速导航取消仍需要更长素材、独立冷启动样本和受限设备对照。[原始样本、回归报告与清单](https://github.com/jaybtccoin-alt/Kiwi-Android/actions/runs/47357810077/artifacts/15851389656)

### 启动基线结果

[CI 47358384472](https://github.com/jaybtccoin-alt/Kiwi-Android/actions/runs/47358384472) 的 Android 回归再次通过，调试 APK 为 27,309,254 字节。离线模拟器每种启动状态各取得 5 个有效样本。冷启动中位数 1,796 ms，范围 1,561–2,217 ms。暖启动中位数 1,094 ms，范围 499–1,207 ms，五次均复用原进程。样本量只报告中位数与范围，尚无真机结论。[原始采样与测试报告](https://github.com/jaybtccoin-alt/Kiwi-Android/actions/runs/47358384472/artifacts/15852804001)

将已通过兼容性单测的缓存键优化提交到草稿 PR，供整体验证。Media3 版本和播放器架构继续独立评估。
