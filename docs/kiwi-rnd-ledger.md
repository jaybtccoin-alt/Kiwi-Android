# Kiwi T0–T4 研发记录

## 2026-12-04 · 基线与构建

- 远端 `kiwi/v1` 为 `3b082845735bbc69e95130c16d6584a2376868e7`，其中 `AGENTS.md` 的 blob 为 `c46f6ed4da8a7d5e3ee2f0f6d93f6bbd5305c4b3`。该提交用作独立测量工作的基线。指定的 `7ef2caf` 未出现在完整克隆的对象库中，GitHub 提交查询也返回 422。原提交备份和对应 PR 待取得原工作区、提交包或可访问的完整提交。
- 本地 Java 为 21，缺少 Android SDK、模拟器和 `/dev/kvm`。Gradle 默认缓存目录不可写。将 `GRADLE_USER_HOME` 指向工作区后，Gradle 8.13 wrapper 下载仍返回连接被拒绝。构建未进入编译阶段，本地 APK、测试结果及运行指标均未生成。
- 既往 CI 报告对应早期版本，当前工作以新执行的结果作为验收依据。

## T0 · 模拟器回归入口

PR 工作流使用 Ubuntu 24.04、JDK 17、Android SDK 36 和 x86_64 Google APIs 模拟器。启动前验证 KVM，测试时关闭模拟器 Wi-Fi 和移动数据，使用已有本地元数据、磁盘恢复、加载提示及手势测试。直播用例保持关闭，已有 `Assume` 跳过项会体现在报告中。上传 XML、HTML、构建信息和环境清单。CI 实际执行待验证。

当前范围是功能回归。媒体首帧、切集和内存实验仍需合成视频、原始样本记录和可比较的 baseline/candidate。后续测量应分别记录进程冷启动、应用状态保留的热启动、模拟器系统镜像与版本、依赖解析版本、fixture SHA-256、运行次数及 CPU/GPU 配置。分别输出每次读数、样本数、中位数和离散度。样本量充足时再报告 P95。

## T1 · 源码审计与候选结论

| 候选 | 可核实的代码与版本 | 结论和验证 |
| --- | --- | --- |
| A · 单 ExoPlayer 队列 | 上游 GPL-3.0 `cf3fe7c79f71e083f9d66c5d5826d72c7553fa9c` 和当前基线的 `VideoPlayer.kt` 均使用 Media3 1.8.0 及 3 秒队列预加载。当前播放与排队各持有一个资源槽，释放会先取消读操作并使回调失效。 | 保留作基线。验证快速切集时旧回调失效、资源释放、首帧与内存。无新增依赖。 |
| B · 独立播放器适配层 | MIT 参考 `3e32cb07becf161a947e4702868a8767eacfd7e8` 的 `model/Player.kt` 有可替换的 `Video` 接口、计时推进与提前准备，`playback/ExoVideo.kt` 使用 ExoPlayer 包装，版本目录显示 Media3 1.11.1。审阅的两个路径没有使用 `DefaultPreloadManager`。 | 可用测试替身研究生命周期边界。独立实现前先验证停止、暂停、销毁期间回调与释放的顺序，暂缓引入架构层。复制 MIT 代码须保留原许可和版权声明。 |
| C · DefaultPreloadManager | 当前依赖已有单队列预加载。 | 暂缓。先核实 Media3 1.8.0 的构造器、共享组件及释放语义，再与 A 比较。 |
| D · 双播放器交接 | `xycvip/hongguoTV` HEAD `efd1814ecae9912b15db8e4370634ca3027fac58`。 | 已核实引用，双播放器主张与许可待查。优先判断解码器数量、峰值内存和回收成本，暂缓。 |
| 补充参考 | `fyworld/hongguoTV` `4473e0b4ad921bddd49822c4335a3ab04762f7b1`，`Sxuan-Coder/open-apex-drama` `c304a719ef833e3389f569b5e3acae17d416a6bd`，`jycao2/hongguoTV` `81ea42f99c708a1f77849b1a2fcbdeed269e9db7`。 | 已核实引用，代码路径、声明与许可待核查。 |

## T2 · 首页刷新与依赖实验

`HongguoViewModel.requestHome` 在刷新时以空 `FeedState` 开始，通过 `homeVersion`、协程取消和 owner 对比阻止旧响应覆盖当前页面。`GuessFeedPager` 已将磁盘历史的读取和写入放到 `Dispatchers.IO`，并只继承相同 owner 的内存 ID。保留同 feed 同 owner 的可见数据是可测假设。测试应覆盖切换 feed 或 owner、过期请求、同 owner 刷新失败和重试，还要独立比较可见内容等待时间与列表重组。暂未更改生产逻辑。Media3 升级应在独立分支对照 release notes、APK、兼容性和播放器回归。

## T3–T4 · 实验与验收

先运行 A 的合成媒体基线，保留原始数据，再分别比较 B/C。D 的启动条件是来源核实及双解码器预算。使用相同素材重复测量缓冲、首帧和切集，并记录内存、快速导航及销毁结果。当前没有候选有足够运行证据进入生产，也没有真机测量。此批基础设施的回滚是还原工作流与脚本提交，应用源码无需回滚。
