# 林登思维导图 · Linden

在 Mac 上用键盘把一个想法展开成一张能随时修改的思维导图。

[English](README.en.md) · [官网](https://woodui.com/linden/) · [下载最新版](https://github.com/woodti/linden/releases/latest) · [使用手册](https://woodui.com/linden/docs/) · [反馈问题](https://github.com/woodti/linden/issues)

免费开源，采用 [MIT 许可证](LICENSE)。
目标为 Apple Silicon、macOS 26 及以上，使用 Swift 6、SwiftUI 与 AppKit。文档保存在本机。

![林登思维导图的京都漫游计划示例](docs/overview.png)

[窄窗口实机截图](docs/compact.png) · [架构与格式](docs/ARCHITECTURE.md) · [应用图标](docs/icon.png)

## 安装

使用 Homebrew 安装。

```bash
brew install --cask woodti/tap/linden
```

也可以[下载经 Apple 公证的 DMG](https://woodui.com/linden/download/latest.dmg)，将 Linden 拖入「应用程序」。已手动安装的用户可以继续通过应用菜单「检查更新」升级，无需再装一份。聚焦可搜索「林登思维导图」或「Linden」。

从 0.2.0 起，应用使用 Sparkle 自动检查、下载和安装已签名的新版本，可以在设置中关闭。0.1.0 用户需要先覆盖安装一次。导图库保存在 `~/Library/Application Support/Linden/Library.json`，重要导图可导出 JSON 备份。

## 切换语言

应用支持简体中文和英文，默认跟随 macOS。可在「系统设置 → 通用 → 语言与地区 → 应用程序」中为 Linden 单独选择语言，重新打开后生效。已有导图标题和内容保持原文。

## 在画布下方打开 AI 终端

按 **⇧⌘T** 或点工具栏的终端按钮，选择 Codex、Cursor 或 agy，再点「启动」。林登调用你已安装的 `codex`、`cursor-agent` 或 `agy`。每个工具有独立会话，切换或收起面板时保留进程。拖动分隔线可以调整高度，停止按钮会结束当前工具。退出林登时会关闭这些会话。

「插入导图指令」会把读取导图和提交修改的提示词填入输入区。补充具体要求，检查后再发送。工具权限与费用由所选服务决定。默认工作目录为 `~/Library/Application Support/Linden/Agents`，可在「启动选项」里修改目录或指定可执行文件。只运行可信工具，默认目录不提供权限隔离。详见 [终端与 CLI 指南](docs/CLI.md)。

## CLI 与 AI 自动化

Homebrew 安装时包含 `linden` 命令。如果 Homebrew 提示信任要求，请先查看 [Cask 定义](https://github.com/woodti/homebrew-tap/blob/main/Casks/linden.rb)，按需运行 `brew trust --cask woodti/tap/linden` 再安装。

打开一张导图，在终端运行 `linden live read` 读取画布和版本标识。AI 可用 `linden live apply --if-revision <版本标识>` 把整批操作直接写入当前图。画布立即刷新，按 ⌘Z 一次撤销，也可以执行 `linden live undo` 和 `linden live redo`。请只授权可信的本机工具。

`linden schema` 输出补丁协议，`linden read active` 读取已保存的快照，`linden apply` 批量编辑，`linden open` 交回桌面应用。详见 [CLI 示例和接口说明](docs/CLI.md)。

## 从一张图开始

首次打开显示一张可编辑的虚构旅行示例。按 ⌘N 新建，输入中心主题后按回车确认。按 Tab 添加子主题，输入标题，按回车确认，再按回车添加同级主题。编辑时按 Tab 可直接继续向下展开。

| 操作 | 方式 |
| --- | --- |
| 选中、改名 | 单击、双击，或方向键、⌘↩ |
| 展开或折叠 | 空格或悬停后的圆形按钮 |
| 移动分支 | 拖到新父主题，⇧Tab 提升一级，⌥⌘↑ / ↓ 调整同级顺序 |
| 复制、剪切、粘贴分支 | ⌘C、⌘X、⌘V。也能从纯文本粘贴多行大纲 |
| 撤销、重做 | ⌘Z、⇧⌘Z |
| 平移与缩放 | 拖空白处、触控板滚动和捏合、鼠标滚轮、⌘0 适合窗口 |
| 样式、布局 | 工具栏画笔可改图标、系统色，切换双向或向右布局 |
| 查找 | ⌘K 查主题和命令，可定位折叠分支内的主题 |
| 拓展分支 | ⇧⌘I 或工具栏星光按钮，编辑建议后再添加 |
| 导入 | ⌘O 打开 UTF-8 文本、Markdown 大纲或林登 JSON |
| 导出 | 右上角分享菜单可导出 Markdown、JSON、PNG、PDF |

侧栏中右键导图可重命名、复制或删除。宽度不足 900 点时侧栏自动收起，可用窗口左上角的侧栏按钮重新打开。退出前请留意是否有保存失败提示。通过「帮助」菜单可在本地生成反馈文本，由使用者自行决定是否分享。

## 智能拓展

### OpenAI 兼容接口

在「林登思维导图 → 设置」填写服务地址、API Key 和模型 ID，然后点「保存配置」。可从预设选 OpenAI、DeepSeek、本机 Ollama，或者填写自己的网关。使用 [Chat Completions](https://developers.openai.com/api/reference/resources/chat/subresources/completions/methods/create) 的消息格式，密钥作为 Bearer 令牌发送。仅支持 Responses API 或使用自定义认证头的服务无法直接接入。

| 服务 | 服务地址示例 | 模型 ID |
| --- | --- | --- |
| OpenAI | https://api.openai.com/v1 | 按账号实际可用模型选择 |
| [DeepSeek](https://api-docs.deepseek.com/) | https://api.deepseek.com | deepseek-flash 等 |
| 本机服务 | http://localhost:11434/v1 | 填写已安装的模型名 |
| 自定义网关 | https://example.org/proxy/v1 | 填写网关提供的完整模型 ID |

可以粘贴完整的 /chat/completions 地址。远端服务需使用 HTTPS，回环地址支持 HTTP 和免密。请勿把密钥放在 URL 中。「测试并获取模型」只查询 [模型列表](https://developers.openai.com/api/reference/resources/models/methods/list)，若服务不支持 /models，可跳过测试并手填模型 ID。

密钥优先从该地址对应的登录钥匙串读取，仅 OpenAI 和 DeepSeek 官方地址分别支持 ~/.env 中的 OPENAI_API_KEY 和 DEEPSEEK_API_KEY。修改地址会清空尚未保存的密钥输入，已保存的密钥留在原地址名下。旧版 DeepSeek 用户仍可使用原钥匙串条目。

选择主题后按 ⇧⌘I，切到「OpenAI 兼容接口」并点击「生成建议」。确认时请核对目标地址、模型和标题。确认后仅将标题和固定指令发送给指定服务，可能产生 API 费用。林登在本机去重和预览结果。请勿发送未经授权的工作内容。

### 系统写作工具

在主题上右键选择「写作工具」，或按 ⌥⇧⌘W。也可以在智能拓展面板编辑大纲，选中文字后点击「写作工具」，确认内容后再加入导图。「写作工具」由 macOS 提供，可能会根据用户操作和系统设置使用外部扩展。林登不会直接调用 Siri 或千问扩展。可用性与 Apple 端侧模型分别检测。

### Apple 智能

使用 Foundation Models 的 SystemLanguageModel.default。仅在点击生成时使用中心主题、当前主题和少量已有子主题作为上下文。建议可以先修改，再一次性插入和撤销。不会自动转到其他服务。设备不符合条件、系统未开启或模型未就绪时，面板显示原因，仍可手动粘贴带缩进的大纲，如下所示。

```text
周末计划
  城市散步
  阅读
下周准备
  整理资料
```

deviceNotEligible 表示当前系统没有向应用提供所请求的端侧模型。Siri 和千问扩展的可用性需分别判断。

## 本地开发

需要 Swift 6.2 或更新版本与 macOS 26 或更新 SDK。底部终端使用 [SwiftTerm 1.99.6](https://github.com/migueldeicaza/SwiftTerm/tree/v1.99.6)（MIT）。首次构建由 SwiftPM 下载 [Sparkle](https://github.com/sparkle-project/Sparkle)，详见其[许可声明](https://github.com/sparkle-project/Sparkle/blob/2.11.0/LICENSE)。

```bash
swift build
swift test
VERSION=0.7.0 scripts/build-app.sh
```

脚本构建 arm64 Release，生成图标和本地化资源，优先使用 Developer ID Application 签名，找不到证书时才回退到 ad-hoc。产物在 dist/。设置 BUILD_DMG=0 可只生成应用。应用使用 Sparkle 2.11.0 更新，核心模块只依赖 Apple 框架。公开分发所需的更新源、签名及公证说明见架构文档。

## 设计参考

- [MindNode 键盘操作](https://www.mindnode.com/support/guides/keyboard-shortcuts) 提供了子主题、同级主题和大纲操作的参考。
- [Freeplane 开源项目](https://github.com/freeplane/freeplane) 的层级分支、折叠与键盘浏览是画布交互参考。
- [Apple Liquid Glass](https://developer.apple.com/documentation/SwiftUI/Applying-Liquid-Glass-to-custom-views) 用于系统工具栏和悬浮缩放控件。
- [Apple 端侧模型可用性](https://developer.apple.com/documentation/foundationmodels/detecting-available-apple-foundation-models) 用于区分模型状态。
