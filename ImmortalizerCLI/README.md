# Immortalizer CLI

以 `mobile` 身份在该账户的正常主目录环境运行 `immortalizer help` 查看用法。除帮助外，命令要求实际和有效 UID 都属于 mobile，拒绝 root。`status` 和 `list` 查询配置，无法判断应用是否正在运行。`enable com.example.reader` 与 `disable com.example.reader` 只更改名单，不启动应用。`feature enable` 和 `feature disable` 独立控制全局开关。`immortalizer refresh` 只重发刷新通知，不读取或写入配置。

新输入的应用标识区分大小写，限 1–255 个 ASCII 字符，至少两段，以点分隔，每段以字母或数字开头，可含连字符。不会检查应用是否已安装。历史名单只要求为字符串数组。保留无关的旧字符串，`list` 将控制字符、空格、双引号、反斜杠和非 ASCII 字符显示为 `\uXXXX`，空字符串显示为 `""`。

## RootHide 权限与安装

根项目使用 RootHide Theos 和 `THEOS_PACKAGE_SCHEME=roothide`，在引入 `aggregate.mk` 前添加 `SUBPROJECTS += ImmortalizerCLI`。沿用 `com.sergy.immortalizer`，逻辑路径为 `/usr/bin/immortalizer`。仅 CLI 通过 `immortalizer_CODESIGN_FLAGS` 引用 `Resources/entitlements.plist`，申请 [RootHide 所列权限](https://github.com/roothide/Developer/blob/main/entitlements.md) `platform-application`、`com.apple.private.security.no-sandbox`、`com.apple.private.security.storage.AppBundles`、`com.apple.private.security.storage.AppDataContainers`。这些权限涉及沙盒限制及应用包和数据容器访问，范围较广。只运行可信来源的工具。未添加 root 服务，也不为插件或面板设置这些权限。

## 偏好与失败恢复

[iOS SDK 的 NSUserDefaults.h](https://github.com/theos/sdks/blob/master/iPhoneOS16.5.sdk/System/Library/Frameworks/Foundation.framework/Headers/NSUserDefaults.h) 说明单键写入落在接收者的域、当前用户、任意主机。CLI 显式使用 `kCFPreferencesCurrentUser` 和 `kCFPreferencesAnyHost`，不写自身标准域。

- `com.apple.springboard` 的 `ImmortalForegroundBundleIDs` 缺省为空数组。名单修改从首次读取到写后确认使用项目共享锁，只能协调使用同一把锁的写者。加入时不新增重复项，移出时移除目标的所有匹配项。
- `com.sergy.immortalizer.prefs` 的 `isEnabled` 为布尔值，缺省开启。已符合目标状态时不写入、不发通知。全局操作、只读查询和 `refresh` 均不申请名单锁。

写后同步并比较指定域和具名 NSUserDefaults 的读值，确认后发送 `com.sergy.immortalizer.preferenceschanged`。签名权限是否生效、沙盒或容器是否隔离偏好以及 SpringBoard 实际读取结果均须单独核实。即使两套 API 在 CLI 内返回相同值，也可能读到同一缓存或隔离域。通知没有接收回执，SpringBoard 可能无响应。若命令超时或中断，写入结果可能不明，先重新查询 `status` 和 `list`，确认配置后再运行 `immortalizer refresh`。

## 退出码

`0` 成功或无需变更，`2` 用法错误，`3` 用户或主目录不符，`4` 读取失败、受管、域不一致或写前值已变，`5` 数据格式异常，`6` 写后同步或读回未确认，`7` 通知发送失败，可用 `immortalizer refresh` 重试，`8` 名单锁获取失败，未写入。
