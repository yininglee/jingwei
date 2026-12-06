# 经纬 Jingwei

经纬是一款 macOS 应用，用画布整理目标与事件，并按天记录执行情况。应用使用 SwiftUI 构建，无需第三方依赖。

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
