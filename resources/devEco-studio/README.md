# DevEco Studio 使用指南

## 版本

- DevEco Studio: 6.1.1
- HarmonyOS SDK: 5.0+
- compatibleSdkVersion: 6.0.2(22)

## 常见问题

### 编译缓存污染

**现象：** 源码改了但编译结果不变

**解决：** Build → Clean Project

### 模拟器启动慢

**解决：** 
- 首次启动耐心等待
- 后续启动会更快
- 确保电脑内存充足（建议 16GB+）

### 签名配置

- 调试签名：DevEco 自动生成
- 发布签名：需要在 AppGallery Connect 申请证书和 Profile

### 热重载

- ArkTS 支持热重载
- 修改代码后保存即可预览
- 复杂改动需要重新编译

## 快捷键

| 快捷键 | 功能 |
|--------|------|
| Ctrl+Shift+F | 全局搜索 |
| Ctrl+Shift+R | 全局替换 |
| Ctrl+D | 复制当前行 |
| Ctrl+/ | 注释/取消注释 |
| Alt+Enter | 快速修复 |
