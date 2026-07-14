# ArkTS 踩坑大全

> 溢出笔记开发过程中遇到的所有 ArkTS / ArkUI 坑，持续更新。

## 渲染

| 坑 | 现象 | 解决 |
|----|------|------|
| WebGL 不存在 | Canvas 没有 WebGLRenderingContext | 用 WebView 替代 |
| CSS @keyframes 不生效 | WebView 中动画不播放 | 改 JS 动画 |
| position 百分比不生效 | Stack 中偏移异常 | 用 translate |
| backgroundBlurStyle 盖掉 linearGradient | 模糊和渐变只能选一个 | 二选一 |
| Web 组件小尺寸不渲染 | 64×64 不显示 | 最小 200×200 |
| animator()/AnimatorResult/matrix4 不存在 | 编译报错 | 用 setInterval + rotate |

## 语法

| 坑 | 现象 | 解决 |
|----|------|------|
| 无解构赋值 | `[a,b]=arr` 编译报错 | 用索引访问 |
| 无 FontWeight.SemiBold | 编译报错 | 用 Medium |
| 无 FontWeight.Light | 编译报错 | 用 Lighter |
| @Builder 内不能声明 const | 编译报错 | 放 struct 级别 |
| ForEach lambda 不能调 this 方法 | 编译报错 | 预计算到 @State |

## 组件

| 坑 | 现象 | 解决 |
|----|------|------|
| @Builder 返回 void | 不能链式 .onClick()/.onHover() | 拆分行写 |
| .animation() 返回 void | 后面不能链其他方法 | 拆分 |
| @Prop 与内置属性同名 | transform/borderRadius/textColor 冲突 | 改名 |
| @CustomDialog 是弹窗组件 | 普通用 @Component | 区分使用场景 |
| .onHover() 渲染时可能立即触发 | 状态异常 | 用 .onClick() 切换代替 |

## 媒体

| 坑 | 现象 | 解决 |
|----|------|------|
| media.AVPlayerState 不存在 | SDK 6.1.1 枚举缺失 | 用 string 判断 |
| GradientDirection.BottomRight | 编译报错 | 正确是 RightBottom |

## 工具

| 坑 | 现象 | 解决 |
|----|------|------|
| 编译缓存污染 | 源码改了编译结果不变 | Clean Project |
| 外部工具写中文变问号 | 编码问题 | 在 DevEco 内写 |
| PowerShell heredoc 传中文 | 编码必坏 | 先写 .py 文件再执行 |
| str.replace() 静默失败 | 找不到目标不报错 | 替换后验证 |

## 布局

| 坑 | 现象 | 解决 |
|----|------|------|
| Column 中 margin-top | 只加空白，不移动组件 | 用 offset |
| 卡片 padding-top | 视觉底部超出容器 | 注意容器尺寸 |
| build() 中不能调方法 | 只能读 @State | 计算放 aboutToAppear |

## Web 组件

| 坑 | 现象 | 解决 |
|----|------|------|
| WebviewController 必须先绑定 Web 组件 | aboutToAppear 中调 loadData 失败 | 用 onControllerAttached 回调 |
| compatibleSdkVersion 必须三段式 | 6.1 不行，要 6.0.2 | 注意版本号格式 |
