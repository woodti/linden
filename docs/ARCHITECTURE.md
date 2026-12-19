# 林登 v0.7 架构

## 数据与编辑

LindenCore 仅引用 Foundation 与 FoundationModels，无 SwiftUI 或 AppKit。MindMap 是独立的值类型。所有树操作使用可编码的 Patch，先在副本中应用，校验通过后才提交。移动操作先检查目标是否在子树内，再删除源节点、重新定位目标。粘贴分支为每个节点生成新 UUID。

本地单用户图库保存在 `~/Library/Application Support/Linden/Library.json`。图库包含 schemaVersion、maps 和 active。单图导出包含 schemaVersion、metadata、oneSided 与 root。两种版本号当前均为 1，metadata 是字符串键值对。根节点 id 同时是导图 id。Topic 由 id、title、可选的 symbol 和 tint、folded、children 组成。tint 为系统色索引 0 至 5。每图限制 5000 个主题、60 层深度、每个标题 1 至 256 字。读取时拒绝未知版本和重复标识，读取失败时停用对原图库的写入。后续版本须保留 v1 解码路径。

界面层保留最多 100 次修改前的值快照，撤销历史仅在会话内有效。文本草稿由 NSTextField 的系统编辑器持有，确认后才提交。写入防抖 350 毫秒，使用原子文件替换，退出时再次尝试保存。当前实现会编码整个图库，大规模图库性能未做压力验证。避免同时运行多个实例编辑同一份图库。

Markdown 用一级标题表示中心，缩进两格表示更深一层。导入支持标题、无序列表与逐行文本，多个顶层项目使用文件名作为中心。Markdown 保留标题及层级，JSON 还保留布局、样式和折叠状态。PNG 和 PDF 输出当前可见分支，忽略平移、缩放与选中框。超大位图会提示改用 PDF。

## 布局与渲染

Diagram 自底向上计算可见子树高度，再自顶向下定位。双向布局先右后左交替分配根分支，单向布局全部向右。AppKit 测量系统字体，Board 保存布局结果，平移和缩放仅改变坐标变换。导出视图复用同一套绘制函数。SwiftUI 管理主窗口、导航分栏、工具栏和面板。窄屏隐藏侧栏，用户可以手动恢复。

## 模型服务

IdeaProvider 是模型边界。LocalIdeas 使用系统端侧模型生成字符串数组，去重后展示在大纲编辑器内。用户确认后通过单次 insert 补丁写入。

ChatEndpoint 规范化地址并隔离密钥。ChatCompletions 使用 OpenAI 兼容的非流式请求，默认只传 model 和 messages。仅 DeepSeek 官方端点附加其特定的思考模式和 JSON 参数。返回值支持 titles 对象、字符串数组、代码块中的 JSON 和无序列表。界面确认对话框持有所选标题、模型和目标地址的快照。所有响应去重在本机执行，父节点和已有分支只供本地逻辑使用。

系统写作工具使用 [AppKit Writing Tools](https://developer.apple.com/documentation/appkit/writing-tools)。节点编辑区使用 NSTextField 的字段编辑器。大纲使用独立 NSTextView，调用前恢复焦点，写作期间避免覆盖输入法标记或系统选区。

使用无缓存的临时会话，阻止跟随重定向。服务端错误映射到本地提示，不回显响应体和请求头。Keychain 中只保存用户显式输入的密钥，读取 ~/.env 时不执行脚本。开发版还可读取工作目录的 .env。用户选择的服务地址和模型名称保存在 UserDefaults。仅在官方地址下读取对应环境密钥。0.2 的 DeepSeek 配置在首次启动时迁移，图库格式仍是 v1。

## 签名、公证与更新

普通构建供本地调试。公开发行使用已配置的 Apple 公证凭据和林登专属 Sparkle 钥匙串签名身份。项目内只有更新公钥。以下示例假设已导出 NOTARY_PROFILE 环境变量。

```bash
swift build
swift test
VERSION=0.7.0 RELEASE=1 scripts/build-app.sh
scripts/test-local-feed.sh
```

构建脚本按从内到外的顺序签名 Sparkle、辅助进程和应用，开启 Hardened Runtime。Apple 接受应用后装订票据，随后制作、签名、公证和装订 DMG。最后 sign-appcast.sh 用钥匙串身份 app.woodti.linden 为最终 DMG 和 XML 签名并复验，输出 dist/appcast.xml。签名后禁止改写 XML 字节或二次封装 DMG。

[更新组件](https://sparkle-project.org/documentation/customization/) 默认每天检查，自动下载及安装。SURequireSignedFeed、SURequireFeedBundleIdentifier 和 SUVerifyUpdateBeforeExtraction 均已启用。更新地址为 https://raw.githubusercontent.com/woodti/linden/main/appcast.xml 。仓库根目录的 appcast.xml 和安装包分别带有签名。发布新版本时，先在 GitHub Release 上传 v版本号 对应的最终 DMG，再原样复制 dist/appcast.xml 到仓库根目录，发布到 main。发布后运行 scripts/check-update.sh，从临时 0.6.0 测试包执行一次仅查版本的在线检查。test-local-feed.sh 仅通过回环地址验证签名清单和版本发现，不会下载或安装升级。

版本 0.3.0 的应用和 DMG 已获 Apple 公证，已用公开 HTTPS 更新源和 Sparkle 验证版本发现。0.1.0 正式安装包未内置 Sparkle，须手动升级一次。

## 本地化

应用按 macOS 的应用语言选择 Resources 下的 zh-Hans 或 en 资源。用户数据不参与本地化。新增翻译时同步更新两个 Localizable.strings 表及名称资源，保留相同的格式参数。运行 swift test 检查键与占位符。无资源包的 SwiftPM 开发进程使用中文源字符串。首次创建示例时按当前语言填入主题。

## 命令行

LindenCLI 只依赖 LindenCore。MapFile 统一桌面和命令行文件解码。MapCommand 将 JSON 数组转换成已有 Patch，逐条校验并返回完整副本。文件模式读取已保存的图库，结果通过独立文件交还应用。使用 scripts/test-cli.sh 做管道和失败路径测试。发行脚本先签名 Contents/Helpers/linden 再签名应用，Homebrew 将它链接成 linden。详见 [CLI](CLI.md)。

## 实时编辑

LiveChannel 在当前用户的 Application Support/Linden 下创建权限 0600 的 Unix 域套接字 live.sock。独占文件锁防止第二个实例抢占，重启后清理失效套接字。两端使用 getpeereid 核对有效 UID。每个连接传递一次带长度前缀的 JSON 请求和响应，帧上限 16 MiB。接口仅支持 read、apply、undo、redo，读写不接受外部文件路径。同一 UID 的本机进程属于同一信任范围。

后台队列处理通信，主线程串行校验版本、构建候选图库、原子保存、记录撤销并刷新画布。标题编辑、拖动和模态操作期间返回 busy。版本是会话内随机 UUID，修改或切换选中节点时失效。无变化的批次不生成历史。历史记录标注是否来自实时命令，图形界面与 CLI 复用同一组栈，后者只转移当前导图栈顶的实时步骤。没有后台文件轮询或断线重试。运行 scripts/test-live.sh 可在隔离用户目录验证打包后的应用与 CLI。

## 内嵌 AI 终端

AgentTool 在核心层解析绝对路径并构建最小化的终端环境。签名应用的 Contents/Helpers 排在 PATH 首位。AgentConsole 保存按工具区分的 AgentSession，SwiftTerm 的 LocalProcessTerminalView 在伪终端中直接启动可执行文件。收起面板仅移除视图，会话仍可恢复。停止和退出会终止托管的子进程。林登不保存终端对话，外部工具可以按各自设置存储历史。

「插入导图指令」使用固定的本地化文本，无回车、导图内容或密钥。实时写入沿用 0.6.0 的版本控制和单批撤销，刷新画布时保留终端键盘焦点。SwiftTerm 仅链接到界面目标，打包时附带其 MIT 声明。
