# 双端日记卡片与模板

用户已认可卡片、组合、按日模板以及隐私和备份改进，授权设计与计划随实现落地。保留每天一篇、补写、锁屏保护和原有八栏读写。避免破坏旧数据，采用增量迁移。内置八栏继续按 shared/format.md 的 0 到 7 存储，显示顺序由模板决定。评分与三击入口保持固定在顶部。隐私内容只经现有独立密码保护的隐私日记操作，普通卡片不可把隐藏当成加密。

## 两端交换约定

普通 Diary/Day 新增 cards 字符串，缺失或空串代表旧版。非空是 JSON.stringify 的快照对象，如下。

```json
{"v":1,"template":{"id":"daily","name":"日常","version":1,"items":[{"id":"4","title":"随笔","kind":"text"},{"id":"c-energy","title":"精力","kind":"number","unit":"分","stats":true}]},"values":[{"id":"c-energy","text":"0"}]}
```

- template 是该日完整快照，不引用可变库。内置项 id 固定为字符串 "0" 到 "7"，使用 fields，kind 为 text。自定义 id 为 c- 开头的字母数字或连字符，最长 64，创建后保持不变。kind 取 text、check、number、rating、habit、time、progress、question、mood、table、link、photo。数字用十进制文本，进度与评分 0 到 100，habit 用 0 或 1。values 只保存自定义值，每个 id 一项。模板切换时将旧有未出现的自定义项与有内容的内置项保留在新快照末尾并设 hidden，任何移除不清除正文。内置字段继续使用原有照片与语音语义。
- item 可选字符串 hint、icon、group、unit、seed、color、height、carry，布尔 hidden、collapsed、stats。color 使用 default、blue、green、orange、purple，height 使用 normal、compact、tall。carry 为 copy、unfinished、reference 或空，取昨日同 ID 记录，禁止覆盖手写内容。title 最长 60，template.name 最长 60，template.id 1 到 64 个 ASCII 字母数字或连字符。模板最多 64 项，唯一 ID。每日 cards 最多 256 Ki UTF-16 字符，违反约束拒绝写入，不能静默丢失。普通归档和加密备份包括快照，模板库属于本机设置。原有资料缺少此字段时按旧布局读取。
- 本地 cardLibrary 设置为 JSON 字符串，结构为 {"v":1,"templates":[],"defaultId":"","weekday":"","weekend":"","monthEnd":"","dates":[]}，dates 项为 {"day":"YYYY-MM-DD","id":"..."}。优先日期、月末、周末或工作日、默认。模板库可通过复制粘贴单模板 JSON 交换，禁止带 values。模板保存新版本，既有日记展示原快照，旧非空日记不自动改版。空白日记首次填写时绑定模板，也允许手动应用。默认模板仍为 PDCA。模板定义和普通卡片不得存放私密数据。

## 图片、隐私与恢复

- days 是从周一 1 到周日 7 的显示星期，自动套用时隐藏当天不显示的卡片。隐藏状态不影响搜索和备份。
- attachments 将照片下标 index 映射到卡片 id。复用原随笔图片存储，过滤图片时同步重排下标。显式输入的 0 要保留，未填写的空值不计入统计。
- 私密文本卡片连同标题保存在独立加密的隐私日记内。评分三击后仍需密码。退出后不在普通界面保留明文。模板库和复盘摘录仅使用普通卡片。
- 导出前再次验证应用密码。阅读 ZIP 支持按内容筛选，去除 JPEG 元数据时遇到不支持的格式即终止。恢复前生成经过验证的加密快照，保留最近两份。日期筛选仅针对日记，其他类型独立选择。合并不会自动删除已有记录。

## 复盘

按周、月、季度、年分别保存本机布局。调整显示顺序和名称时保留四个原始字段的身份，按同一周期继承上期改进。季度从自然季度首日开始。加密备份交换四栏正文与手动计划标记，已有日记快照和复盘正文不随布局变化而改写。
