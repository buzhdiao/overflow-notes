# PDCA 日记 Android 版

原生 Kotlin 与 Jetpack Compose，支持 Android 9 及以上。和鸿蒙版共用[归档格式](../../shared/format.md)。两端各自保存数据，通过文件手动迁移。

## 试用与安装

在 GitHub Actions 的 Android APK 工作流中，打开成功运行，下载 PDCA-Android-debug 并解压。将 APK 传到手机，使用系统安装器打开。调试版包名为 `com.weike.overflownotes.debug`。调试签名仅用于测试。正式分发前需要正式签名、调整版本号、完成隐私与权限审查和真机验收。

流水线默认使用临时调试证书。不同证书无法覆盖安装。卸载前务必在「设置 → 导出、备份与恢复 → 创建加密备份」导出到应用之外，确认密码可用。设备内的自动备份会随卸载丢失。如需同签名升级，可在仓库 Secret `ANDROID_DEBUG_KEYSTORE_B64` 中配置标准 Android debug.keystore 的 Base64 内容。仅 master 分支的非 PR 运行读取该值。请勿放入正式签名密钥。

## 已实现

- 每天自动建档，前后翻页、选日期补写。分数默认显示 0，主动确认的零分计入均分。随笔排在 PDCA 前。支持心情、标签、收藏、时间、图片和调用系统中文语音识别。
- 前一天 A 自动带入 P，编辑或清空后独立保存。计划可勾选、延期、放弃，未完成项可转入 A。可按周、月和年复盘，查看均分与任务完成数。
- 日记搜索、相册、历史与回收站，外观支持字号、粗体、行距、深色与提示开关。普通和加密笔记本支持笔记搜索、编辑、历史及回收站。
- 本地数据库和分块照片一起存入 SQLCipher，数据库随机密钥由 Android Keystore 包装。可选应用锁和加密笔记本生物识别。每日分数连续点三次进入隐私日记，每次都需要独立密码，熄屏或离开应用退出。
- 手动天气随时可填。自动天气默认关闭，开启后向 [Open-Meteo](https://open-meteo.com/en/docs) 发送保留两位小数的经纬度，保存地点坐标、采集时间和结果。用于非商业测试，商业分发前需要确认服务授权。后台获取位置还需系统允许后台定位。系统语音服务可能联网，取决于设备配置。
- WorkManager 按本地时间计划凌晨 1 点执行建档、可选提醒、天气和备份，系统省电可能推迟任务。下次打开应用会补建漏掉的日期。没有历史观测时可手动补写。自动备份由用户开启，按日保留最近 7 份，使用本机保存的随机密码。

## 构建与测试

准备 JDK 17、Android SDK Platform 35 和 Build Tools 35.0.0，设置 ANDROID_HOME。仓库根目录执行以下命令，跨端测试还需要 Node.js 22.13 以上。

```bash
npm ci --prefix tests --ignore-scripts
tests/android-interop.sh :app:assembleDebug :app:bundleRelease :app:lintDebug
```

也可在本目录运行 `./gradlew :app:assembleDebug`。APK 输出到 `app/build/outputs/apk/debug/app-debug.apk`。未签名的发布包位于 `app/build/outputs/bundle/release/app-release.aab`，用于后续签名和分发。

## 验收范围

本地 JVM 测试覆盖日记规则和归档互通。鸿蒙端在 Node 模拟环境运行原有读写代码。需在设备上另外检查首次启动、离线重启、权限拒绝、图片选择、语音服务、解锁和熄屏、跨日后台任务、存储空间不足及升级恢复。当前版本尚未移植鸿蒙版全部目标分解、复盘图表和笔记本管理操作。ZIP 选择器需要支持随机访问的本地文件。
