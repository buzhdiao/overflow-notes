# 溢出笔记 Overflow Notes

> 29天，一人 + 两个AI，从立项到上架的鸿蒙原生笔记应用。
>
> 🧠⚙️☕ AI溢出品牌首个落地产品。

## 📱 关于

「溢出笔记」是一款 HarmonyOS NEXT 原生笔记应用，面向追求效率与美感的用户。

### 核心功能

| 功能 | 说明 |
|------|------|
| Markdown 编辑 | 自研解析器，6种语法，零依赖 |
| 图文卡片导出 | 小红书 3:4 / 抖音 9:16 / 通用 16:9 |
| 主题系统 | 27套配色，16 Token 动态派生 |
| 卡片模板 | 12套磨砂玻璃模板，配置驱动 |
| 文档导入 | .txt / .md / .docx |
| 加载动画 | 13种（7 Lottie + 5 数学曲线 + Rose Spinner） |

### 技术栈

- **语言：** ArkTS
- **框架：** ArkUI（Stage 模型）
- **架构：** ArkTS + WebView 混合架构
- **数据库：** @ohos.data.relationalStore
- **最低版本：** HarmonyOS NEXT 5.0
- **包名：** `com.weike.overflownotes`

## 🚀 快速开始

### 安装

华为应用市场搜索「溢出笔记」或「Overflow Notes」

### 本地构建

```bash
# 需要 DevEco Studio 6.1.1 + HarmonyOS SDK 5.0+
cd apps/harmonyos
hvigorw assembleHap
```

## 📂 目录结构

```
overflow-notes/
├── apps/harmonyos/          # 📱 鸿蒙 App 源码（47个 .ets 文件）
├── docs/                    # 📖 开发文档
│   ├── architecture/        #   架构决策记录
│   ├── design/              #   设计文档
│   ├── workflow/            #   协作工作流
│   └── postmortem/          #   事故复盘
├── ai-collaboration/        # ⭐ AI 协作实验记录
│   ├── team/                #   角色定义
│   ├── sessions/            #   关键对话复盘
│   ├── prompts/             #   Prompt 模板
│   └── methodology/         #   方法论沉淀
├── tools/                   # 🔧 自研工具链
├── resources/               # 🌐 外部工具索引
├── assets/                  # 🎨 设计资源
└── media/                   # 📸 宣传素材
```

## 🧠 这不是一个普通的开源项目

核心实验：**人类 + AI 协作开发**

| 成员 | 身份 | 模型/工具 | 职责 |
|------|------|-----------|------|
| Weike | 人类 | — | 测试、决策、手动传话 |
| lolo | 紫色小猫 | OpenClaw + MiMo v2.5 Pro | 创意、审美、代码实现 |
| Dex | 深蓝猫头鹰 | Codex + DeepSeek v4 Pro | 架构、重构、深度推理 |

**协作模式：** 手动传话（lolo ↔ Weike ↔ Dex），无自动对接。

详见 [AI 协作实验](ai-collaboration/)

## 🔧 技术亮点

- **ArkTS + WebView 混合架构：** H5 渲染 UI，ArkTS 处理逻辑，JSBridge 通信
- **零第三方库：** 自研 Markdown 解析器、自研导出逻辑
- **16 Token 动态派生主题系统：** AppStorage 驱动，22 文件接入
- **组件截图导出：** componentSnapshot → PixelMap → PNG → 系统相册

## ⚠️ 关键踩坑（精选）

| 坑 | 解决 |
|----|------|
| 编译缓存污染 | Clean Project |
| Web 组件 64×64 不渲染 | 最小 200×200 |
| @Builder 返回 void | 不链式调用 |
| 无解构赋值 | 索引访问 |
| media.AVPlayerState 不存在 | SDK 6.1.1 用 string |
| @Prop 与内置属性同名 | 改名 |

完整踩坑表 → [docs/pitfalls.md](docs/pitfalls.md)

## 💥 事故复盘（公开处刑）

- [6.28 MusicPage 代码覆盖灾难](docs/postmortem/2026-06-28-musicpage.md)
- [7.3 布局调试信任危机](docs/postmortem/2026-07-03-layout.md)

## 📊 开发数据

| 指标 | 数值 |
|------|------|
| 开发天数 | 29天 |
| 工作时长 | 200+ 小时 |
| 代码文件 | 47 个 .ets |
| 编译错误 | 数百次 |
| 文档产出 | 60+ 份 |
| 迭代版本 | ProfileCard 14版、LoadingAnimSelector 9版 |

## 🛠️ 开发工具

| 工具 | 用途 |
|------|------|
| DevEco Studio | 鸿蒙开发 IDE |
| v0.dev | AI UI 生成 |
| bolt.new | AI 代码生成 |
| OpenClaw | AI Agent 框架（lolo） |
| Codex | AI 编码助手（Dex） |

详见 [resources/](resources/)

## 📜 开源协议

- **代码：** [MIT License](LICENSE)
- **设计资源：** [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)

## 🤝 贡献

欢迎 Issue 和 PR！详见 [CONTRIBUTING.md](CONTRIBUTING.md)

## 💜 品牌

**AI溢出** — AI不是工具，是搭档，一起成长。

紫 `#8B5CF6` / 青 `#06B6D4` / 粉 `#F472B6`

---

🧠⚙️☕
