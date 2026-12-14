# Immortalizer · RootHide 2.3.0

本分支基于 [sergealagon/Immortalizer 12e33c8](https://github.com/sergealagon/Immortalizer/tree/12e33c85681f0943aeda0ba884eb31712acdcec1)，保留原作者署名及 GPL-3.0-or-later 许可。包标识为 `com.sergy.immortalizer`。来自其他软件源的 `com.dao.immortalizer` 使用不同标识，包管理器不会把两者识别为同一升级。两者仍可能占用同名文件和同一组 SpringBoard 方法，请勿混装。

## 使用

- 长按桌面图标可为单个应用开启或关闭真后台。控制中心主按钮可切换当前应用，长按模块可选锁定和通知。启用可能增加耗电，系统仍可能终止应用。
- 设置入口名为“真后台 Immortalizer”。资源包括简体中文及英文。依赖兼容 RootHide 的 PreferenceLoader、AltList、CCSupport 以及 mobilesubstrate 兼容实现。设置面板在解析应用列表前加载 AltList。
- 以 `mobile` 用户在设备端运行 `immortalizer help`。可用 `status`、`list`、`enable <bundle-id>`、`disable <bundle-id>`、`feature enable`、`feature disable` 和 `refresh`。命令只管理配置，不启动目标应用。`status` 反映配置，不能证明进程仍活跃。
- 仅 CLI 申请四项范围较广的权限。请先阅读 [权限、命令和退出码](ImmortalizerCLI/README.md)。桌面、控制中心和 CLI 使用同一把非阻塞文件锁修改名单。遇忙时请查询实际状态后再操作。旧包和其他程序可能未遵守此协议。

## 编译

使用 [RootHide Theos](https://github.com/roothide/theos) 与 iPhoneOS16.5.sdk，具体版本见 [GitHub Actions](.github/workflows/build.yml)。CI 先固定版本安装 ldid、dpkg、xz、Perl 和 `IO::Compress::Lzma`。

```sh
python3 -B -m unittest discover -s Tests -v
make clean THEOS_PACKAGE_SCHEME=roothide
make package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=roothide ARCHS='arm64 arm64e'
```

CI 在 `2.3.0` 后附加构建序号，检查 DEB 架构 `iphoneos-arm64e`、插件、设置面板、控制中心、语言文件和终端工具的签名权限。源码测试与编译结果均不能代替设备验证。

## 应用冻屏的静态分析

`Tweak.xm` 中有两条可能影响系统转场的路径。

1. 原版 `setDeactivationReasons:` 对任何非零值都直接返回。此分支已改为关闭总开关时透传所有参数。开启后仍沿用上游行为，影响范围可能超出名单。
2. 总开关打开且应用命中名单时，`FBScene` 的 `updateSettings:withTransitionContext:completion:` 遇到空转场上下文会跳过原实现和完成回调。若调用者等待完成或需要其他场景设置，可能出现画面或交互停滞。本分支保留此行为。未确定回调类型、事务要求及具体设备的派发情况，不能直接补调回调。

目前只做了静态审查。关闭后透传后续事件，不保证恢复先前遗漏的事务。确定某次冻屏的实际原因需要同一转场的场景事件、线程采样和系统超时日志。安装后仍需验证设置读写、四个组件加载、前后台切换、锁屏、解锁、通知和关闭恢复。
