import { Configuration, ConfigurationConstant, AbilityConstant, UIAbility, Want } from "@kit.AbilityKit"
import { DiaryPalette } from "../model/DiaryPalette"
import { window } from "@kit.ArkUI"
import { ThemeManager } from "../common/ThemeManager"

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
  }

  onConfigurationUpdate(config: Configuration): void {
    if (config.colorMode !== undefined) {
      DiaryPalette.refresh(this.context, config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK)
    }
  }

  onDestroy(): void {
  }

  async onWindowStageCreate(windowStage: window.WindowStage): Promise<void> {
    // 初始化主题系统（注入AppStorage）
    await ThemeManager.init(this.context)
    DiaryPalette.refresh(this.context, this.context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK)

    windowStage.loadContent("pages/DiaryPage", (err) => {
      if (err.code) {
        console.error("[OverflowNotes] Failed to load diary:", JSON.stringify(err))
        return
      }
    })

    windowStage.getMainWindow().then((win: window.Window) => {
      const updateBars = (): void => {
        const palette = AppStorage.get<DiaryPalette>('diaryPalette') ?? new DiaryPalette()
        win.setWindowSystemBarProperties({
          statusBarColor: palette.bg, navigationBarColor: palette.bg,
          statusBarContentColor: palette.ink, navigationBarContentColor: palette.ink
        }).catch(() => { console.warn('System bars unavailable') })
      }
      this.context.eventHub.on('diaryAppearance', updateBars)
      updateBars()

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
    this.context.eventHub.off('diaryAppearance')
  }

  onForeground(): void {
  }

  onBackground(): void {
    this.context.eventHub.emit("diaryBackground")
  }
}
