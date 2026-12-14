# Immortalizer · RootHide 中文衍生版

[简体中文说明与冻屏静态分析](README.zh-Hans.md) · [CLI 使用与权限说明](ImmortalizerCLI/README.md) · [构建状态与制品](https://github.com/ygxmm/Immortalizer-RootHide/actions)

基于原作者 [sergealagon/Immortalizer](https://github.com/sergealagon/Immortalizer)，上游基线 commit `12e33c85681f0943aeda0ba884eb31712acdcec1`。保留 Serge Alagon 署名和 GPL-3.0-or-later 许可证。候选包 ID `com.sergy.immortalizer`，与截图中的 `com.dao.immortalizer` 不同；请勿与其他 Immortalizer 改包混装，因为其可能覆盖相同安装路径或拦截相同系统方法。

此衍生版目标为 RootHide 环境，并添加简体中文、控制中心名单事务、命令行等内容。真后台行为可能增加耗电、影响场景切换或导致应用无法正常退出。请在自己的设备上谨慎验证，勿直接用于关键应用。

## 构建与证据边界

[GitHub Actions](https://github.com/ygxmm/Immortalizer-RootHide/actions) 使用 RootHide Theos 与固定的 iOS 16.5 SDK。源码合同测试、原生编译、DEB 检查、设备安装和实际使用属于不同验证层级。CI 成功不代表已经完成设备兼容或冻屏修复验收。

本仓库基于 GPL-3.0-or-later 发布。细节见 [LICENSE](LICENSE) 及[中文说明](README.zh-Hans.md)。
