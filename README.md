> **izerok/OutcomeGo-baremetal** — OutcomeGo 裸机虚拟机仓：上游
> `jingyi0605/OutcomeGo` 产品 + Debian 13 VM 原生 systemd 部署（无
> Docker）+ 首启浏览器建号（一次性 setup 码）。预装 qcow2 见
> Releases（prerelease，三分片 + SHA256SUMS），构建/导入/首启步骤、
> 与功能 fork `izerok/OutcomeGo` 的差异、8787 与 6200–6299 只放
> LAN/Tailscale 的警告，见
> [deploy/baremetal/README.md](deploy/baremetal/README.md)。
> 本仓不含功能 fork 的产品功能（服务器切换、Bark/额外通知渠道、
> 活动面板、统筹群）。
>
> **基线口径（2026-12-16）**：上游 `jingyi0605/OutcomeGo` v0.2.0 已于
> 2026-12-16 17:17 CST 正式发布（head `12c91c2`）；本仓当前镜像基线仍为
> `cfa2b48`（上游 `2fd7c15` + 裸机移植），**尚未同步 v0.2.0、未重打镜像**。
> 同步 v0.2.0 待功能 fork `izerok/OutcomeGo` 同步验收后再进行。按 C 双轨
> 口径，裸机/单容器/Pages 等部署形态留 fork 维护、不提上游；产品功能
> 上游化与部署留 fork 分开推进。本次仅更新口径说明，未改构建与部署逻辑。

<p align="center">
  <img src="docs/images/outcomego-logo.png" alt="OutcomeGo 标志" height="180">
</p>

<h1 align="center">OutcomeGo</h1>

<p align="center">
  <b>本地部署，做更懂你的 AI 个人助理</b>
</p>

<p align="center">
  部署在你自己的电脑上，记住你的偏好、项目和工作习惯，<br>
  在它自己的电脑里替你干活，需要你拿主意时再来问你。
</p>

<p align="center">
  <img src="https://img.shields.io/badge/许可证-GPL--3.0-blue" alt="许可证 GPL-3.0">
  <img src="https://img.shields.io/badge/桌面端-Electron%20%2B%20React-2b3137?logo=electron&logoColor=white" alt="桌面端 Electron + React">
  <img src="https://img.shields.io/badge/服务端-Bun%20%2B%20TypeScript-f9f1e1?logo=bun&logoColor=black" alt="服务端 Bun + TypeScript">
  <img src="https://img.shields.io/badge/PostgreSQL-17-336791?logo=postgresql&logoColor=white" alt="PostgreSQL 17">
  <img src="https://img.shields.io/badge/Docker-就绪-2496ed?logo=docker&logoColor=white" alt="Docker 就绪">
  <img src="https://img.shields.io/badge/Android-8.0%2B-3ddc84?logo=android&logoColor=white" alt="Android 8.0+">
  <img src="https://img.shields.io/badge/iOS-18%2B-000000?logo=apple&logoColor=white" alt="iOS 18+">
</p>

<p align="center">
  中文 | <a href="README.en.md">English</a>
</p>

<p align="center">
  <a href="#亮点">亮点</a> · <a href="#快速开始">快速开始</a> · <a href="#应用">应用</a> · <a href="#文档">文档</a>
</p>

## 亮点

<h3 align="center">做懂你的、属于你的个人助理</h3>

<p align="center">记住你的偏好、项目和工作习惯，不用每次从头交代。</p>

<p align="center">
  <img src="docs/images/highlights/assistant.zh.webp" alt="动画：周报先写结论、出差坐靠窗、订餐不要辣等记忆汇入助理，助理按这些偏好写周报、约会议、排行程" width="720">
</p>

<br>

<h3 align="center">你拥有的，是一支会接力的团队</h3>

<p align="center">拉进一个群，各司其职，在共享文件上一棒接一棒。</p>

<p align="center">
  <img src="docs/images/highlights/team.zh.webp" alt="动画：研究、撰写、审阅三个机器人依次接过同一份文件，找齐资料、写好初稿、核对无误" width="720">
</p>

<br>

<h3 align="center">每个机器人，一台电脑</h3>

<p align="center">独立的屏幕，浏览器、文件、表格都能用，随时观看，随时接管。</p>

<p align="center">
  <img src="docs/images/highlights/computer.zh.webp" alt="动画：机器人在自己的电脑上打开浏览器查价格、整理文件、制作表格，用户随时点击接管" width="720">
</p>

<br>

<h3 align="center">累活留给机器人，你的精力留给决策</h3>

<p align="center">能办的自己办完，要你定的，才用一张卡片来问你。</p>

<p align="center">
  <img src="docs/images/highlights/decide.zh.webp" alt="动画：多项工作自行完成，只有“报价用哪一版”弹出决策卡片等用户选择" width="720">
</p>

<br>

<h3 align="center">不会甩锅，只会甩给你成果</h3>

<p align="center">先定验收标准，交付时逐条对照，附上依据。</p>

<p align="center">
  <img src="docs/images/highlights/outcome.zh.webp" alt="动画：数据有出处、结论有依据、附对比表三条验收标准逐条打勾，汇成一份竞品分析报告" width="720">
</p>

<br>

<h3 align="center">随手一拖，就能开聊</h3>

<p align="center">在任意应用里，把文件或图片拖到机器人浮窗，立刻发起对话。</p>

<p align="center">
  <img src="docs/images/highlights/dock.zh.webp" alt="动画：把其他应用里的图片和文件拖到机器人浮窗，附上一句话后发送" width="720">
</p>

<br>

<h3 align="center">在你休息的时候，ta们还在继续</h3>

<p align="center">按计划或按事件开工，这台电脑开着就不会停。</p>

<p align="center">
  <img src="docs/images/highlights/routines.zh.webp" alt="动画：表盘从深夜走到早晨，依次整理收件箱、跟踪竞品动态、汇总经营数据、生成晨间简报" width="720">
</p>

<br>

<h3 align="center">将你的工作和生活都接进来</h3>

<p align="center">微信、飞书、钉钉、高德、Notion、邮件、NAS 等应用，都可以集成。</p>

<p align="center">
  <img src="docs/images/highlights/connect.zh.webp" alt="动画：微信、飞书、钉钉、高德、Notion、邮件、NAS 等应用图标环绕在助理周围" width="720">
</p>

<br>

<h3 align="center">数据归你，模型任选</h3>

<p align="center">对话、文件和记忆都存在这台电脑上，模型随时可换。</p>

<p align="center">
  <img src="docs/images/highlights/yours.zh.webp" alt="动画：数据收进代表这台电脑的球体内，球体外的 ChatGPT、Claude、DeepSeek、Qwen、Ollama 可随时切换" width="720">
</p>

<p align="center"><sub>使用云端模型、语音、搜索或第三方插件时，相关内容会发送给对应的服务商；希望模型也留在本地，可接入 Ollama 等本地模型服务。</sub></p>

## 快速开始

把服务端部署在你自己的电脑上，再用桌面端或手机连接它。

你需要一台 **x64 或 arm64 机器**，运行 **面向 Linux 容器的 Docker Engine** 和 **Docker Compose 2.20+**。
建议 **8 GB 内存**和 **8 GB 可用磁盘**。在 macOS 和 Windows 上，Docker Desktop 会提供引擎和 Compose。
参见[环境要求](docs/getting-started/installation.md#requirements)。

### 1. 安装服务端

在将要托管助理的机器上运行。

**macOS / Linux**

```sh
curl -fsSL https://github.com/jingyi0605/OutcomeGo/releases/latest/download/install.sh | sh
```

**Windows PowerShell**

```powershell
irm https://github.com/jingyi0605/OutcomeGo/releases/latest/download/install.ps1 | iex
```

安装器会下载 OutcomeGo CLI，把它加入 `PATH`，并启动引导式设置。不需要 Node.js 和 Bun。

### 2. 完成设置

选择连接方式，然后创建你的 OutcomeGo 用户名和密码。设置默认使用局域网或 VPN 上的私有连接，
启动服务端，并打印你的**服务器地址**。
设置中包含私有 Tailscale HTTPS、公开 HTTPS 和已有代理等选项。使用
`outcomego setup --advanced` 可调整更多服务端设置。

### 3. 打开应用

[下载桌面端](https://github.com/jingyi0605/OutcomeGo/releases/latest)，输入设置时得到的服务器地址，并用刚创建的账号登录。
应用随后会帮你用 ChatGPT 或 Claude 登录，或用 OpenAI、Anthropic、OpenRouter 的 API 密钥连接模型，并检查它能否回复。
然后创建你的第一个 bot 并发给它一个任务。要使用自己的模型服务，请在桌面端的
**设置 → 模型**中添加服务商；也可以在主机上执行 `outcomego provider add`。
标准协议、自定义服务商和本地模型的说明参见[模型服务商](docs/configuration/models.md#use-your-own-model-server)。

主机和 Docker 必须保持运行，bot 和例行任务才能工作。关闭应用后，服务端的工作会继续。
当 bot 需要访问你的物理电脑时，请保持桌面端打开。

## 应用

| 应用 | 获取方式 |
| --- | --- |
| macOS（Apple 芯片）、Linux（x64）和 Windows（x64）桌面端 | [GitHub Releases](https://github.com/jingyi0605/OutcomeGo/releases/latest) |
| Android 8.0+ | [GitHub Releases](https://github.com/jingyi0605/OutcomeGo/releases/latest) 或[从源码构建](apps/android/README.md) |
| iPhone / iPad（测试版） | [从源码构建](apps/ios/README.md) |

所有应用都连接到你的服务端进行聊天和查看实时屏幕。大多数服务端设置（例如模型）都在桌面端里。

## 常用命令

```sh
outcomego status    # 检查服务端及其版本
outcomego doctor    # 诊断设置或连接问题
outcomego setup     # 更改连接方式
outcomego update    # 更新 CLI 和服务端，带备份和回滚
```

日常运维参见[服务端命令](docs/manage/server.md)、
[远程访问](docs/configuration/remote-access.md)、
[备份](docs/manage/backups.md)和[故障排查](docs/manage/troubleshooting.md)。

## 文档

- [FORK.md](FORK.md)：本分支的署名、分支规则、标识符和改动清单。
- [服务端设置](docs/configuration/server.md)：设置完成后在哪里修改各项设置。
- [插件](docs/usage/plugins.md)：连接账号并控制 bot 的访问权限。
- [托管如何工作](docs/overview/architecture.md)：什么运行在哪里，什么必须保持开启。
- [注意力驾驶舱设计理念](docs/20261126-注意力驾驶舱设计理念.md)：关于注意力、决策和委托的长期设计思考。
- [从源码开发](docs/development/from-source.md)：从源码运行并执行检查。

## 与 OpenTeam 的关系

OutcomeGo (formerly aiTeamOS), an independent fork of OpenTeam, not affiliated with or endorsed by upstream.

OutcomeGo 是 OpenTeam 的独立 fork，与上游没有隶属关系，也未获得其背书。署名、分支规则和改动清单见 [FORK.md](FORK.md)。

### 致敬源项目

OutcomeGo 之所以存在，是因为 OpenTeam 是一个非常出色的项目，我们想先说这一点。
[Raghav Pillai](https://github.com/raghavpillai) 构建了一套完整的自托管 AI Agent 工作方式：
每个 bot 拥有真实的电脑，在任务之间保留记忆和登录状态，能在群聊中协作，按计划运行例行任务，
并通过桌面端和移动端随时找到你。架构清晰，产品打磨精细，迭代速度令人惊叹。
本仓库的一切都建立在这项工作之上，我们会有选择地、定期合并上游的更新，持续从中受益。

## 许可证

OutcomeGo 采用 [GNU 通用公共许可证 v3.0](LICENSE)，与 OpenTeam 相同。部分捆绑的第三方组件，
例如 noVNC、字体和少数插件，保留各自的许可证，许可证文件随组件一并提供。
“OpenTeam”及其标志属于上游作者。

部署和使用前请阅读[使用协议](docs/20261207-使用协议.md)，其中说明了机器人角色扮演以及何时可以自称真人。
