# 经纬 Jingwei

经纬是一款 macOS 应用，用画布整理目标与事件，并按天记录执行情况。应用使用 SwiftUI 构建，无需第三方依赖。

## 下载与安装

支持 macOS 14 或更高版本，兼容 Apple 芯片和 Intel 芯片。直接下载即可安装，无需安装 Xcode 或 Swift。

1. [下载经纬 macOS 安装包](https://github.com/yininglee/jingwei/releases/latest/download/Jingwei-macOS.zip)。
2. 在 Finder 的「下载」文件夹中双击 `Jingwei-macOS.zip`，解压出「经纬」。
3. 把「经纬」拖到 Finder 左侧的「应用程序」，然后在「应用程序」中双击打开。

此版本尚未经过 Apple 公证。如果首次打开时提示无法验证开发者，确认安装包来自本仓库后，在「系统设置 → 隐私与安全性」中点按「仍要打开」。[Apple 支持说明](https://support.apple.com/zh-cn/102445)

## 功能

### 在画布上拆解目标

拖动卡片布置画布，把事件关联到目标或拆成子事件。比如在「建立运动习惯」下安排「晨间跑步」和「力量训练」，再把后者拆成「核心练习」和「训练后拉伸」。

![目标与事件画布，展示运动目标、事件和子事件的关系](docs/screenshots/goal-canvas.jpg)

### 记录每次执行

点开事件，记录执行时间和备注。「力量训练」的详情也会汇总「核心练习」和「训练后拉伸」的执行记录，方便回看整个训练计划。

<img src="docs/screenshots/event-details.jpg" alt="力量训练的事件详情，包含上级目标、执行记录和子事件" width="350">

### 选出今日三件事，按日回顾

每天从画布选出最多三件事，在侧栏查看执行状态。通过事件旁的「···」菜单可以固定事件，让它每天占用一个名额。点击日历上的日期，即可查看那天的执行时间和备注。

<img src="docs/screenshots/daily-calendar.jpg" alt="侧栏执行日历，显示所选日期的三条执行记录" width="350">

首次运行会生成一份示例工作区，可在应用内清除示例。工作区数据保存在本机 `~/Library/Application Support/Jingwei/workspace.json`。

## 从源码运行

需要 macOS 14 或更高版本，以及 Swift 5.10 或更高版本的工具链。请在仓库根目录执行以下命令。

```sh
swift run Jingwei
```

以下命令将应用打包为支持 Apple 芯片和 Intel 芯片的 `dist/经纬.app`。

```sh
./Scripts/build-app.sh
```

运行工作区逻辑检查。

```sh
./Scripts/check-workspace.sh
```

## 许可证

[MIT](LICENSE)
