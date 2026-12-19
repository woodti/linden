import { mkdirSync, copyFileSync, writeFileSync, readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
process.chdir(fileURLToPath(new URL('.', import.meta.url)))
const base = '/linden/'
const site = 'https://woodui.com'
const repo = 'https://github.com/woodti/linden'
const brew = 'brew install --cask woodti/tap/linden'
const release = JSON.parse(readFileSync('release.json','utf8'))
const write = (file, content) => writeFileSync('dist/' + file, content)
mkdirSync('dist/en/docs', {recursive:true})
mkdirSync('dist/docs', {recursive:true})
for (const asset of ['overview.png','overview-en.png','icon.png']) copyFileSync('../docs/'+asset,'dist/'+asset)
for (const asset of ['site.css','site.js','release.json']) copyFileSync(asset,'dist/'+asset)
for(const en of [false,true]){
 const t = (zh,eng) => en ? eng : zh
 const path = en ? 'en/' : ''
 const home = base + path
 const brand = t('林登思维导图','Linden')
 const alt = t('用林登整理的京都漫游计划，包含六个分支','A weekend trip to Kyoto with six branches in Linden')
 const shot = base + t('overview.png','overview-en.png')
 const tagline = t('一张图，理清思路。','Map your thoughts.')
 const desc = t('用键盘拓展分支，拖动主题调整结构。导图保存在 Mac 上，随时导出。','Build a mind map from your keyboard. Drag branches to rearrange them. Keep your maps on your Mac.')
 const link = (url, name) => '<a href="'+url+'">'+name+'</a>'
 const download = '<a class="button" href="'+base+'download/latest.dmg"><svg width="19" height="19" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12 3v12m-5-5 5 5 5-5M4 15v4q0 2 2 2h12q2 0 2-2v-4"/></svg>'+t('免费下载 Mac 版','Download for Mac')+'</a>'
 const guide = t('使用手册','User guide')
 const steps = [
  ['Tab',t('添加子主题','Add a child'),t('从一个中心词开始，按 Tab 往下拆分。','Start with one idea and break it into smaller parts.')],
  ['↩',t('添加同级主题','Add a sibling'),t('回车确认标题，再按一次，继续写下一个想法。','Press Return to finish a title, then again for the next idea.')],
  ['⌘ K',t('跳到任意分支','Find a branch'),t('键入关键词，直接定位藏在折叠分支里的主题。','Jump to a matching topic, even inside a collapsed branch.')]
 ]
 const manual = [
  [t('从第一个主题开始','Start with a topic'),t('按 ⌘N 新建，输入中心主题，回车确认。双击主题可以改名。空格折叠或展开，⌘0 让整张图适合窗口。','Press ⌘N, type the central topic and press Return. Double-click to rename a topic. Space toggles branches. ⌘0 fits the map to the window.')],
  [t('整理分支','Organize branches'),t('把分支拖到新父主题上，或按 ⇧Tab 提升一级。⌥⌘↑ 和 ⌥⌘↓ 调整顺序。用画笔改图标与颜色，切换双向或向右布局。⌘Z 撤销修改。','Drag a branch to a new parent or press ⇧Tab to promote it. Use ⌥⌘↑ and ⌥⌘↓ to reorder. The brush changes colors, icons and layout. Undo with ⌘Z.')],
  [t('让 AI 提供备选思路','Brainstorm with AI'),t('选中主题，按 ⇧⌘I。可以直接粘贴带缩进的大纲，或在系统支持时使用 Apple 端侧模型和写作工具。deviceNotEligible 表示 macOS 未向林登提供端侧模型。写作工具单独检测。','Select a topic and press ⇧⌘I. Paste an outline or use Apple’s on-device model and Writing Tools when available. If you see deviceNotEligible, macOS has not made its model available to Linden. Writing Tools are checked separately.')],
  [t('配置兼容接口','Connect a provider'),t('在设置里填写支持 OpenAI Chat Completions 的服务地址、API Key 和模型 ID。可选择 DeepSeek、本机 Ollama 或自定义网关。密钥按地址保存在钥匙串。确认生成后，仅向指定接口发送所选标题和固定指令，服务商可能收费。','In Settings, enter an OpenAI-compatible Chat Completions URL, API key and model ID. Choose DeepSeek, local Ollama or another provider. Keys are stored per URL in Keychain. Once confirmed, only the selected title and fixed instructions go to the endpoint. Fees may apply.')],
  [t('导入、导出和备份','Import, export and back up'),t('⌘O 导入 Markdown、文本或 JSON。用工具栏导出 PNG、PDF 或 Markdown。备份请选 JSON，它会保留图标、布局与折叠状态。','Import Markdown, text or JSON with ⌘O. Export PNG, PDF or Markdown from the toolbar. Choose JSON to preserve icons, layout and folded branches.')],
  [t('在画布下方运行 AI 工具','Open an AI terminal'),t('按 ⇧⌘T，选择本机已安装的 Codex、Cursor Agent 或 agy，点击「启动」。进入对话后点「插入导图指令」，补充要求并确认发送。收起面板后会话继续运行。工具可能读取整张图，请留意权限和费用。','Press ⇧⌘T to start an installed copy of Codex, Cursor Agent or agy. Choose Insert Map Prompt, add your request and review it before sending. Hiding the panel keeps sessions running. Agents can read the full map. Review permissions and fees.')],
  [t('切换语言和更新','Language and updates'),t('在系统设置的「通用 → 语言与地区 → 应用程序」为林登选择英文或简体中文，重启后生效。应用菜单可手动检查更新，自动检查和安装可以在设置里关闭。','Choose English or Simplified Chinese in System Settings → General → Language & Region → Applications and reopen Linden. Check for updates in the app menu or change automatic updates in Settings.')]
 ]
 const keys = '<div class="keys">'+steps.map(([k,h,p])=>'<section><kbd>'+k+'</kbd><h3>'+h+'</h3><p>'+p+'</p></section>').join('')+'</div>'
 const cli = `<section class="cli" id="cli"><div><h2>${t('把大纲交给 AI 迭代','Iterate with an AI agent')}</h2><p>${t('按 ⇧⌘T 在画布下方打开 Codex、Cursor Agent 或 agy。让 AI 直接修改导图，按 ⌘Z 撤销整批修改。','Press ⇧⌘T to open Codex, Cursor Agent or agy below your map. Watch edits appear and press ⌘Z to undo a batch.')}</p>${link(repo+'/blob/main/docs/CLI.md',t('查看 CLI 文档 ↗','Read the CLI guide ↗'))}</div><pre><code>linden live read
linden live apply changes.json
linden live undo
linden live redo</code></pre></section>`
 const install = `<section id="download"><h2>${t('在 Mac 上开始','Get Linden for Mac')}</h2><p>Apple silicon · macOS 26+ · <span data-version>${release.tag}</span> · MIT</p>${download}
 <div class="terminal"><code>${brew}</code><button id="copy" type="button" aria-live="polite">${t('复制','Copy')}</button></div>
 <details><summary>Homebrew ${t('提示需要信任？','asking for trust?')}</summary><p>${link('https://github.com/woodti/homebrew-tap/blob/main/Casks/linden.rb',t('查看安装定义','Review the cask'))} · ${t('确认后运行以下命令，再重新安装。','If you trust it, run this command and retry.')}</p><code>brew trust --cask woodti/tap/linden</code></details>
 <p class="hash">SHA-256 <span data-sha>${release.sha256}</span></p></section>`
 for(const docs of [false,true]){
 const suffix = docs ? 'docs/' : ''
 const title = brand+' · '+(docs ? guide : t('Mac 原生思维导图','Native mind maps for Mac'))
 const other = base+(en?'':'en/')+suffix
 const body = docs ? `<article><a href="${home}">← ${brand}</a><h1>${guide}</h1>${manual.map(([h,p],i)=>'<h2>'+h+'</h2><p>'+p+'</p>'+(i===0?keys:'')).join('')}</article>${cli}` :
 `<section class="hero"><h1>${tagline}</h1><p>${en ? desc : desc.replace("。导图","。<br>导图")}</p><div class="actions">${download}${link('#download','Homebrew ↓')}</div><small>macOS 26+ · Apple silicon · ${t('免费开源','Free & open source')}</small></section>
 <a class="preview" href="${shot}"><img src="${shot}" alt="${alt}" fetchpriority="high"></a>
 <section class="features"><h2>${t('三个按键，从想法到大纲','From idea to outline in three shortcuts')}</h2>${keys}</section>
 <section class="notes">${[manual[2],manual[4]].map(([h,p])=>'<div><h2>'+h+'</h2><p>'+p+'</p></div>').join('')}</section>${cli}${install}`
 write(path+suffix+'index.html',`<!doctype html>
<html lang="${t('zh-Hans','en')}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>${title}</title><meta name="description" content="${desc}"><link rel="icon" href="${base}icon.png">
<link rel="canonical" href="${site+home+suffix}"><link rel="alternate" hreflang="zh-Hans" href="${site+base+suffix}"><link rel="alternate" hreflang="en" href="${site+base+'en/'+suffix}">
<meta property="og:title" content="${title}"><meta property="og:image" content="${site+shot}"><link rel="stylesheet" href="${base}site.css"><script defer src="${base}site.js"></script></head>
<body><header><nav><a class="brand" href="${home}"><img src="${base}icon.png" width="40" height="40" alt="">${brand}</a>${link(home+'docs/',guide)}<a class="desktop" href="${repo}">GitHub ↗</a><a lang="${t('en','zh-Hans')}" href="${other}">${t('English','简体中文')}</a><a class="nav-btn" href="${home}#download">${t('下载','Get')}</a></nav></header>
<main>${body}</main><footer>${link(en?'/en/':'/','WoodUI')} ${link(repo,'GitHub')} ${link(repo+'/releases',t('版本记录','Releases'))} ${link(repo+'/issues',t('反馈问题','Feedback'))}</footer></body></html>`)
 }
}
