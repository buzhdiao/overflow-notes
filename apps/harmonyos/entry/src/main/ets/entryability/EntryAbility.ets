import { AbilityConstant, UIAbility, Want } from "@kit.AbilityKit"
import { window } from "@kit.ArkUI"
import { ThemeManager } from "../common/ThemeManager"

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
  }

  onDestroy(): void {
  }

  async onWindowStageCreate(windowStage: window.WindowStage): Promise<void> {
    // 初始化主题系统（注入AppStorage）
    await ThemeManager.init(this.context)

    windowStage.loadContent("pages/DiaryPage", (err) => {
      if (err.code) {
        console.error("[OverflowNotes] Failed to load diary:", JSON.stringify(err))
        return
      }
    })

    windowStage.getMainWindow().then((win: window.Window) => {
      // 状态栏透明 + 深色图标
      win.setWindowSystemBarProperties({
        statusBarColor: "#00000000",
        navigationBarColor: "#00000000",
        statusBarContentColor: "#203F36",
        navigationBarContentColor: "#203F36"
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

      // 避开系统栏
      win.setWindowLayoutFullScreen(false)
    })
  }

  onWindowStageDestroy(): void {
  }

  onForeground(): void {
  }

  onBackground(): void {
    this.context.eventHub.emit("diaryBackground")
  }
}
