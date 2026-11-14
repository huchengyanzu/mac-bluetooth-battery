# mac-bluetooth-battery

一个用 Swift / AppKit 编写的 macOS 菜单栏蓝牙电量工具。以已配对设备为基础，尽力合并 IOBluetooth、系统信息和 CoreBluetooth 标准 Battery Service 的电量读数。不依赖第三方库，不包含探测脚本、预编译应用或个人设备记录。

## 功能

- 菜单栏默认显示已连接且有主电量读数的设备中最低的百分比。
- 支持展开所有主电量百分比、仅图标、30 秒至 5 分钟的刷新间隔，以及低电量颜色阈值。
- 菜单列出已连接设备和其他已配对设备；有可用数据时显示左耳、右耳、充电盒电量。
- 可手动刷新、打开蓝牙设置，并可选择创建当前用户的登录启动项。

## 兼容性与重要限制

**仅在 macOS 15.8、Apple Silicon 环境验证。** `Info.plist` 和构建目标声明最低 macOS 13.0，但这不代表已验证 macOS 13/14、其他系统版本或 Intel Mac。不同设备、固件与系统版本的结果可能不同。

- UI 使用公开 AppKit；标准 BLE 电量服务通过公开 CoreBluetooth API 读取。
- 为获取系统未公开提供的部分电量和关联 UUID，Objective-C 桥接层对 IOBluetooth 对象使用 **未公开的 KVC 属性**。这些属性并非稳定 API，系统更新后可能缺失、变更、抛出异常或不再可用；不保证未来兼容或通过 Mac App Store 审核。
- `system_profiler SPBluetoothDataType -json` 用作补充，其输出字段也可能变化。BLE 仅尝试从已连接配对设备关联的 UUID 获取标准服务，不进行通用扫描，不保证所有设备都提供电量。
- 刷新是定时/手动采集，部分来源可能是系统缓存；BLE 读数也可能保留上次成功的值。**不保证实时，不保证与系统设置绝对一致**，也不保证断连后缓存立即失效。
- 菜单的“更新于”表示应用合并/刷新显示的时间，不是设备实际测量时间；主电量和左右耳等字段可能来自不同时间或来源。
- 对 IOBluetooth 私有属性和系统信息，未知/缺失/零值不作为有效电量，显示 `—`。标准 BLE Battery Level 只有在读取成功、数据为一个字节且在 0–100 范围内时才接受；其中明确上报的 `0%` 是有效读数，不是用零填补未知值。
- 类型图标根据通用名称关键词及系统类型推断，可能识别不准。只有左右耳/盒电量而没有主电量的设备不会参与菜单栏最低电量比较。
- 项目不包含发行签名、Apple 公证、自动更新或后台常驻服务的完整产品化保障。

## 构建

需要 macOS 和 Xcode Command Line Tools（提供 `xcrun`、`clang`、`swiftc`、SDK 与 `codesign`）。如尚未安装，请自行运行系统提供的 `xcode-select --install` 并完成安装。

在项目目录执行：

```bash
bash build.sh
```

默认产物为 `.build/BluetoothBattery.app`。脚本仅编译、打包与本地 ad-hoc 签名；**不会安装、启动应用或修改已有安装**。不接受 `--run` 等参数。可用 `BUILD_DIR` 指向专用构建目录，例如：

构建脚本会用系统自带的 `sips` / `iconutil` 把 `AppIcon.png`（1024×1024 PNG）转换成多尺寸 `AppIcon.icns` 并放入应用包，`Info.plist` 通过 `CFBundleIconFile` 引用它。替换该 PNG 即可自定义应用图标。仓库只保存源图；生成的 `AppIcon.iconset` 与 `.icns` 都留在构建目录，不提交。

```bash
BUILD_DIR="$PWD/.build-check" bash build.sh
```

请勿将构建目录设为已安装应用的位置；自定义构建目录与其产物也不要提交到仓库。

## 启动与首次授权

```bash
open ".build/BluetoothBattery.app"
```

应用仅显示在菜单栏，不显示 Dock 主窗口。首次启动并尝试访问蓝牙时，macOS 可能请求蓝牙权限，请自行决定是否允许。若拒绝或没有提示，可在“系统设置 → 隐私与安全性 → 蓝牙”中检查；需要时退出后重新打开。蓝牙关闭、权限不足或设备不提供电量时，可能显示空列表或 `—`，不应将它理解为设备电量为零。

菜单中的“立即刷新”会触发采集；BLE 获取通常异步完成，请稍候。更短间隔不能保证数据更新更快，并可能增加系统信息采集开销。

若要长期使用，可自行将构建的应用复制到固定位置，例如 `~/Applications`，从该位置启动后再按需开启“开机自动启动”。该选项通过当前用户的 `~/Library/LaunchAgents/local.mac-bluetooth-battery.status.plist` 启动应用，不需要管理员权限；依赖目录权限与 `launchctl`，若失败请检查登录项和启动项，当前界面不会报告所有底层错误。移动或重命名应用后应先关闭再重新开启此选项。

此开源副本使用独立标识 `local.mac-bluetooth-battery.status`，不迁移或清理旧版应用及其启动项。若已有旧版本，请自行区分同名应用，避免同时运行。

## 本地数据与隐私

采集在本机进行，代码不向网络上传设备数据。运行时会读取已配对设备的名称、蓝牙地址/UUID、连接状态和可用电量用于匹配与显示；应用会尝试连接目标 BLE 外设读取电量服务，因此并非完全被动读取。菜单设置保存在当前用户的 UserDefaults 中，登录启动项仅在用户主动开启时写入。开源源码不包含个人设备名称、地址、采集快照或固定个人路径，也不提供自动导出设备信息的诊断开关。

报告问题前请主动遮盖截图和日志中的设备名称、地址、UUID、用户名与路径，不要提交应用包、`.build`、`probe`、本地缓存或完整系统信息输出。

## 停用与卸载

```bash
bash uninstall.sh
```

这是**只读位置提示脚本**：仅打印可能的位置，不退出进程、不调用 `launchctl`、不删除文件、不操作 Finder。它不会实际卸载，也不会要求或使用管理员权限。

如需卸载，请先在目标应用菜单取消“开机自动启动”，再“退出”。随后在 Finder 核对应用和启动项属于本项目，明确确认后自行移到废纸篓。不要误删其他同名应用；不要删除整个用户目录或不明路径。偏好设置、系统蓝牙权限记录与旧版启动项不会被脚本修改。

## 源码结构

```text
Sources/
  BTBridge.h / BTBridge.m  IOBluetooth 桥接与私有 KVC 防护
  BatteryProvider.swift   系统信息、CoreBluetooth 与定时采集
  Models.swift            设备模型、数据校验与合并
  DeviceIcon.swift        AppKit 模板图标
  main.swift              菜单栏、设置和用户级登录启动项
AppIcon.png        应用图标源图（1024×1024）
Info.plist                应用元信息与蓝牙用途说明
build.sh                  仅本地构建
uninstall.sh              只读卸载位置提示
LICENSE                   MIT 许可
```

## 许可

[MIT](LICENSE)。软件按原样提供，不附带适用性或兼容性保证。
