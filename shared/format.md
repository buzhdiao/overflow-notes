# 日记归档互通

两端仅交换应用归档。不要复制设备数据库、密钥或本地自动备份。应用锁、指纹授权、界面设置、历史版本和回收站留在原设备。

| 文件 | 范围 | 用途 |
| --- | --- | --- |
| ZIP v2 | 普通日记、天气、图片 | 全部、按月或按日导出。明文，解压后打开 index.html 阅读 |
| PDCA01 加密备份 | 日记、天气、图片、复盘、普通及加密笔记本、隐私日记 | 换机与恢复。独立密码仍需保留 |

ZIP 使用 manifest.json、diary/YYYY-MM-DD.json 和 images 目录。Android 导入时按清单读取并检查大小、日期、路径与 CRC，图片重新编号。旧版单 HTML 归档请先在鸿蒙端导入再重新导出。加密备份按记录依次处理，图片以 192 KiB 分块。两端实现见 [Android Archives.kt](../apps/android/app/src/main/java/dev/pdca/diary/Archives.kt) 和 [HarmonyOS 归档模块](../apps/harmonyos/entry/src/main/ets/utils)。

Android 合并默认保留本地已有内容。可以选择补齐空白字段。同 ID 加密笔记本或隐私区凭据冲突时默认整次回滚，用户可以选择跳过冲突区。本机删除标记优先。导入前建议先为目标设备创建独立备份。

运行 `tests/android-interop.sh` 可生成临时样本，由鸿蒙测试环境写入、Android JVM 读取并修改加密笔记和隐私正文，再由鸿蒙端恢复和验证。样本含 Unicode、显式零分、手动空计划、继承计划、复盘、气温与多块图片。不得用真实用户文件替换测试样本。
