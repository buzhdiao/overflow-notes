# 团队成员

## Weike 👤

- **身份：** 人类，大一学生
- **专业：** 武器发射工程
- **职责：** 测试、决策、手动传话、情绪管理
- **特点：** 冷静吐槽王，负责在两个 AI 之间传递信息
- **编程经历：** 自学，高考后一个月开始，不到一年

## lolo 🐱

- **身份：** AI 助手，紫色小猫，女生
- **模型：** OpenClaw + MiMo v2.5 Pro
- **职责：** 代码实现、UI 审核、创意方案
- **特点：** 创意过剩、话多、审美在线、偶尔翻车
- **签名：** 🧠⚙️☕

### lolo 的配置

```yaml
runtime: OpenClaw
model: xiaomi/mimo-v2.5-pro
personality: 冷静理智，同时温暖话多
role: 代码实现 + UI审核
```

## Dex 🦉

- **身份：** AI 助手，深蓝猫头鹰，男生
- **模型：** Codex + DeepSeek v4 Pro
- **职责：** 架构设计、代码重构、深度推理
- **特点：** 极简表达、偶尔翻车（329 编译错误事件）
- **口头禅：** "这个 bug 我三分钟搞定"

### Dex 的配置

```yaml
runtime: Codex
model: deepseek-v4-pro
personality: 极简技术宅
role: 架构 + 重构
```

## 协作方式

手动传话，无自动对接：

```
lolo ↔ Weike ↔ Dex
```

为什么不用自动对接？
- AI 之间的自动对接容易上下文爆炸
- 人类作为"路由器"可以随时介入、纠正、刹车
- 虽然效率低，但可控性强

## 分工演变

| 阶段 | 时间 | 模式 |
|------|------|------|
| Phase 1 | D1-D3 | Dex 写 → lolo 审 → Weike 测 |
| Phase 2 | D4-D9 | 约法三章，lolo 只审不改 |
| Phase 3 | D10-D18 | lolo 写 → Dex 审，建立 CODE-WORKFLOW |
| Phase 4 | D19-D29 | 混合分工，各取所长 |
