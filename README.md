# 经纬 Jingwei

经纬是一款 macOS 应用，用画布整理目标与事件，并按天记录执行情况。应用使用 SwiftUI 构建，无需第三方依赖。

## 下载与安装

支持 macOS 14 或更高版本，兼容 Apple 芯片和 Intel 芯片。直接下载即可安装，无需安装 Xcode 或 Swift。

1. [下载经纬 macOS 安装包](https://github.com/yininglee/jingwei/releases/latest/download/Jingwei-macOS.zip)。
2. 在 Finder 的「下载」文件夹中双击 `Jingwei-macOS.zip`，解压出「经纬」。
3. 把「经纬」拖到 Finder 左侧的「应用程序」，然后在「应用程序」中双击打开。

此版本尚未经过 Apple 公证。如果首次打开时提示无法验证开发者，确认安装包来自本仓库后，在「系统设置 → 隐私与安全性」中点按「仍要打开」。[Apple 支持说明](https://support.apple.com/zh-cn/102445)

## 功能

- 在画布上拖动节点，把事件关联到目标或其他事件。
- 为事件记录执行时间和备注，在事件及其上级节点查看相关记录。
- 每天从画布选出最多两件事，在侧栏查看今日重点和执行记录。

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
