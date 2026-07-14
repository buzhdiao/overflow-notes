import { AbilityConstant, UIAbility, Want } from "@kit.AbilityKit"
import { window } from "@kit.ArkUI"
import { DatabaseHelper } from "../database/DatabaseHelper"
import { ThemeManager } from "../common/ThemeManager"

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    DatabaseHelper.getInstance().initialize(this.context)
  }

  onDestroy(): void {
  }

  async onWindowStageCreate(windowStage: window.WindowStage): Promise<void> {
    // 初始化主题系统（注入AppStorage）
    await ThemeManager.init(this.context)

    windowStage.loadContent("pages/SplashPage", (err) => {
      if (err.code) {
        console.error("[OverflowNotes] Failed to load Index:", JSON.stringify(err))
        return
      }
    })

    windowStage.getMainWindow().then((win: window.Window) => {
      // 状态栏透明 + 浅色图标
      win.setWindowSystemBarProperties({
        statusBarColor: "#00000000",
        navigationBarColor: "#00000000",
        statusBarContentColor: "#f0e6ff",
        navigationBarContentColor: "#f0e6ff"
      })

      const uiContext = win.getUIContext()

      // 注册 Nunito Black 字体
      uiContext.getFont().registerFont({
        familyName: "Nunito",
        familySrc: $rawfile("fonts/nunito-black.ttf")
      })

      // 注册图标字体
      uiContext.getFont().registerFont({
        familyName: "overflow-icons",
        familySrc: $rawfile("fonts/overflow-icons.ttf")
      })

      // 全屏沉浸
      win.setWindowLayoutFullScreen(true)
    })
  }

  onWindowStageDestroy(): void {
  }

  onForeground(): void {
  }

  onBackground(): void {
  }
}
