# 贡献指南

感谢你对「溢出笔记」的兴趣！

## 如何贡献

### 报 Issue

- Bug 报告：描述复现步骤、设备型号、系统版本
- 功能建议：说明使用场景
- ArkTS 踩坑：欢迎补充到 `docs/pitfalls.md`

### 提 PR

1. Fork 本仓库
2. 创建分支：`git checkout -b feature/your-feature`
3. 提交更改
4. 发起 Pull Request

## 与 AI 协作开发

这个项目的核心实验是「人类 + AI 协作开发」。如果你也想尝试类似的工作流：

### 核心原则

1. **`cp file file.bak`** — 改前备份，10秒能救命
2. **一次只改一个变量** — 不要同时改架构+UI+路由
3. **API 建议必须标"待确认"** — AI 给的 API 不一定存在
4. **编译先跑通，再看效果** — 编译失败 = 新代码不会运行
5. **逐项对比参考设计** — 不能笼统说"到位了"

### 工具链

| 工具 | 角色 |
|------|------|
| OpenClaw | AI Agent 框架，管理 lolo 的记忆和技能 |
| Codex | AI 编码助手，Dex 的运行时 |
| v0.dev | UI 生成，快速出参考设计 |
| bolt.new | 代码生成，快速原型 |
| DevEco Studio | 鸿蒙开发 IDE |

### 协作模式

手动传话：人类在两个 AI 之间传递信息，不做自动对接。

为什么？因为 AI 之间的自动对接容易失控（上下文爆炸、方向漂移）。人类作为"路由器"可以随时介入、纠正、刹车。

详见 [ai-collaboration/methodology/](ai-collaboration/methodology/)

## 编码规范

- ArkTS 强制静态类型
- 不用 `any`（尽量）
- 组件命名：PascalCase
- 文件命名：PascalCase.ets
- 资源引用：`$r('app.type.name')`

## 开源协议

- 代码：MIT License
- 设计资源：CC BY 4.0
