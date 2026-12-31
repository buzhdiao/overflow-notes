import { common } from '@kit.AbilityKit'
import { preferences } from '@kit.ArkData'
import { ThemeManager } from '../common/ThemeManager'
import { hexToRgb, rgbToHex } from '../utils/ColorUtils'

function tint(hex: string, base: number, weight: number): string {
  const rgb = hexToRgb(hex)
  if (!rgb) return hex
  const background = base * (1 - weight)
  return rgbToHex(background + rgb.r * weight, background + rgb.g * weight, background + rgb.b * weight)
}

export class DiaryPalette {
  bg: string = '#F3F6F0'
  paper: string = '#FFFFFF'
  ink: string = '#193F37'
  muted: string = '#586D63'
  accent: string = '#216B56'
  soft: string = '#DCECE3'
  onAccent: string = '#FFFFFF'
  dark: boolean = false
  mode: number = 0

  static refresh(context: common.UIAbilityContext, systemDark: boolean): void {
    const prefs = preferences.getPreferencesSync(context, { name: 'diary_format' })
    const palette = new DiaryPalette()
    const theme = ThemeManager.getConfig()
    palette.mode = prefs.getSync('mode', 0) as number
    palette.dark = palette.mode === 2 || (palette.mode === 0 && systemDark)
    if (palette.dark) {
      palette.bg = tint(theme.primary, 12, 0.04)
      palette.paper = tint(theme.primary, 26, 0.06)
      palette.soft = tint(theme.secondary, 34, 0.13)
      palette.ink = '#F3F5F4'
      palette.muted = '#C1C9CD'
      palette.accent = tint(theme.primary, 255, 0.30)
      palette.onAccent = '#141622'
    } else {
      palette.bg = tint(theme.primary, 252, 0.05)
      palette.soft = tint(theme.secondary, 250, 0.12)
      palette.ink = tint(theme.primary, 23, 0.15)
      palette.accent = tint(theme.primary, 0, 0.42)
    }
    AppStorage.setOrCreate('diaryDark', systemDark)
    AppStorage.setOrCreate('diaryPalette', palette)
    context.eventHub.emit('diaryAppearance')
  }

  static async apply(context: common.UIAbilityContext, mode: number, index: number): Promise<void> {
    const prefs = preferences.getPreferencesSync(context, { name: 'diary_format' })
    prefs.putSync('mode', mode)
    await prefs.flush()
    ThemeManager.apply(index)
    DiaryPalette.refresh(context, AppStorage.get<boolean>('diaryDark') ?? false)
  }
}
