import { preferences } from '@kit.ArkData'
import { hexToRgb, rgbToHsl, hslToRgb, clamp } from '../utils/ColorUtils'

export interface ThemeConfig {
  name: string
  primary: string
  secondary: string
}

export interface ThemeTokens {
  // 空间层（A色 = primary 派生）
  bg: string
  surface: string
  glass: string
  glassBorder: string
  glassLight: string
  gradientEnd: string
  // 前景层（B色 = secondary 派生）
  secondary: string
  secondaryGlass: string
  secondaryLight: string
  textPrimary: string
  textSecondary: string
  textMuted: string
  // 原始色（用于特殊场景）
  primary: string
  primaryGlass: string
  primaryDark: string
  primaryLight: string
  accentDark: string
  secondaryBg: string
}

export const THEMES: ThemeConfig[] = [
  { name: '星夜紫',     primary: '#C4B5FD', secondary: '#67E8F9' },
  { name: '长春花荧光',  primary: '#53579E', secondary: '#E6EC12' },
  { name: '孔雀浅驼',    primary: '#0D7E9E', secondary: '#D7B9A1' },
  { name: '琉璃葡红',    primary: '#2C5CA5', secondary: '#7C2028' },
  { name: '深灰绿橘',    primary: '#185A56', secondary: '#FD742D' },
  { name: '山欢深蓝',    primary: '#CAA73A', secondary: '#0B416F' },
  { name: '萌绿苍粉',    primary: '#7BA67F', secondary: '#D27A9B' },
  { name: '青紫利灰',    primary: '#7A65B4', secondary: '#86817E' },
  { name: '真朱薄花',    primary: '#F08294', secondary: '#7C90A2' },
  { name: '爱马仕深灰',  primary: '#FE8113', secondary: '#363636' },
  { name: '蒂芙尼淡黄',  primary: '#67D2C2', secondary: '#FFDE81' },
  { name: '普鲁斯金',    primary: '#003152', secondary: '#B68E76' },
  { name: '牛油果灰',    primary: '#7FA91F', secondary: '#A8ABB0' },
  { name: '青紫飘蓝',    primary: '#9E72C3', secondary: '#7AA5D7' },
  { name: '马尔斯玫瑰',  primary: '#01847F', secondary: '#F9D2E4' },
  { name: '靛蓝赭香',    primary: '#0C5670', secondary: '#EDB79C' },
  { name: '幽绿春景',    primary: '#56765E', secondary: '#CBDA99' },
  { name: '克莱因蓝橙',  primary: '#022A99', secondary: '#FC8416' },
  { name: '黛蓝藕荷',    primary: '#425066', secondary: '#E4C6D0' },
  { name: '扁豆桃美',    primary: '#9F899E', secondary: '#F2EEEB' },
  { name: '皇家碧落',    primary: '#28517F', secondary: '#C7E1FA' },
  { name: '铜绿蒸栗',    primary: '#549688', secondary: '#F4EAC5' },
  { name: '捣蓝清水',    primary: '#113056', secondary: '#91CFD5' },
  { name: '炭黑甜酷粉',  primary: '#1A1A1D', secondary: '#E6397C' },
  { name: '配色牙色',    primary: '#ED9874', secondary: '#E9EEB9' },
  { name: '深海奶白',    primary: '#122E8A', secondary: '#F5EFEA' },
  { name: '无白茶花红',  primary: '#F1DDDF', secondary: '#E72D48' },
]

const STORE: string = 'overflow_theme'
const KEY_INDEX: string = 'themeIndex'

// ── 基础工具 ──

function hexToRgbArr(hex: string): number[] {
  const rgb = hexToRgb(hex)
  if (!rgb) return [0, 0, 0]
  return [rgb.r, rgb.g, rgb.b]
}

function rgbToHex(r: number, g: number, b: number): string {
  const rr = Math.round(clamp(r, 0, 255))
  const gg = Math.round(clamp(g, 0, 255))
  const bb = Math.round(clamp(b, 0, 255))
  return '#' + rr.toString(16).padStart(2, '0') + gg.toString(16).padStart(2, '0') + bb.toString(16).padStart(2, '0')
}

function hexLightness(hex: string): number {
  const rgb = hexToRgb(hex)
  if (!rgb) return 0.5
  const hsl = rgbToHsl(rgb.r, rgb.g, rgb.b)
  return hsl[2]
}

function lighten(hex: string, amount: number): string {
  const rgb = hexToRgb(hex)
  if (!rgb) return hex
  const hsl = rgbToHsl(rgb.r, rgb.g, rgb.b)
  const newL = clamp(hsl[2] + amount, 0, 1)
  const result = hslToRgb(hsl[0], hsl[1], newL)
  return rgbToHex(result[0], result[1], result[2])
}

function darken(hex: string, amount: number): string {
  return lighten(hex, -amount)
}

function toRgba(hex: string, alpha: number): string {
  const rgb = hexToRgb(hex)
  if (!rgb) return 'rgba(0,0,0,' + alpha.toFixed(2) + ')'
  return 'rgba(' + rgb.r + ',' + rgb.g + ',' + rgb.b + ',' + alpha.toFixed(2) + ')'
}

// ── 空间层派生（A色）──

function gradientEndFrom(hex: string): string {
  const rgb = hexToRgb(hex)
  if (!rgb) return '#4a4780'
  const hsl = rgbToHsl(rgb.r, rgb.g, rgb.b)
  const result = hslToRgb(hsl[0], hsl[1] * 0.45, 0.50)
  return rgbToHex(result[0], result[1], result[2])
}

// ── 前景层派生（B色）──

function textPrimaryFrom(hex: string, isDark: boolean): string {
  const rgb = hexToRgb(hex)
  if (!rgb) return isDark ? '#F5EFFF' : '#1A1A2E'
  const hsl = rgbToHsl(rgb.r, rgb.g, rgb.b)
  if (isDark) {
    const result = hslToRgb(hsl[0], hsl[1] * 0.70, 0.98)
    return rgbToHex(result[0], result[1], result[2])
  } else {
    const result = hslToRgb(hsl[0], hsl[1] * 0.55, 0.12)
    return rgbToHex(result[0], result[1], result[2])
  }
}

function textMutedFrom(hex: string, isDark: boolean): string {
  const rgb = hexToRgb(hex)
  if (!rgb) return isDark ? '#A89CC8' : '#6B6480'
  const hsl = rgbToHsl(rgb.r, rgb.g, rgb.b)
  if (isDark) {
    const result = hslToRgb(hsl[0], hsl[1] * 0.70, 0.82)
    return rgbToHex(result[0], result[1], result[2])
  } else {
    const result = hslToRgb(hsl[0], hsl[1] * 0.45, 0.58)
    return rgbToHex(result[0], result[1], result[2])
  }
}

function textSecondaryFrom(hex: string, isDark: boolean): string {
  const rgb = hexToRgb(hex)
  if (!rgb) return isDark ? '#D0C5E8' : '#4A4260'
  const hsl = rgbToHsl(rgb.r, rgb.g, rgb.b)
  if (isDark) {
    const result = hslToRgb(hsl[0], hsl[1] * 0.75, 0.87)
    return rgbToHex(result[0], result[1], result[2])
  } else {
    const result = hslToRgb(hsl[0], hsl[1] * 0.50, 0.38)
    return rgbToHex(result[0], result[1], result[2])
  }
}

/** 辅色加深版（用于按钮、图标） */
function accentDarkFrom(hex: string): string {
  const rgb = hexToRgb(hex)
  if (!rgb) return '#8b5f7a'
  const hsl = rgbToHsl(rgb.r, rgb.g, rgb.b)
  const result = hslToRgb(hsl[0], hsl[1] * 0.85, 0.35)
  return rgbToHex(result[0], result[1], result[2])
}

/** 辅色页面背景版（比 secondaryGlass 更暗，用于背景层） */
function secondaryBgFrom(hex: string): string {
  const rgb = hexToRgb(hex)
  if (!rgb) return '#4a3f5c'
  const hsl = rgbToHsl(rgb.r, rgb.g, rgb.b)
  const result = hslToRgb(hsl[0], hsl[1] * 0.35, 0.45)
  return rgbToHex(result[0], result[1], result[2])
}

// ── 主派生函数 ──

// ── 派生色往亮/淡雅方向 ──

/** 浅淡化：把颜色往更亮、更淡雅方向推 */
function soften(hex: string, amount: number): string {
  const rgb = hexToRgb(hex)
  if (!rgb) return hex
  const hsl = rgbToHsl(rgb.r, rgb.g, rgb.b)
  const newS = hsl[1] * (1 - amount * 0.4)
  const newL = clamp(hsl[2] + amount * 0.40, 0, 0.95)
  const result = hslToRgb(hsl[0], newS, newL)
  return rgbToHex(result[0], result[1], result[2])
}

/** 原始A色的浅色玻璃版本（用于卡片背景） */
function primaryGlass(hex: string): string {
  const rgb = hexToRgb(hex)
  if (!rgb) return 'rgba(196,181,253,0.25)'
  return 'rgba(' + rgb.r + ',' + rgb.g + ',' + rgb.b + ',0.25)'
}

/** 主色派生深色（用于标题） */
function primaryDarkFrom(hex: string): string {
  const rgb = hexToRgb(hex)
  if (!rgb) return '#2d2b48'
  const hsl = rgbToHsl(rgb.r, rgb.g, rgb.b)
  const result = hslToRgb(hsl[0], hsl[1] * 0.85, 0.18)
  return rgbToHex(result[0], result[1], result[2])
}

/** 主色派生浅色（用于正文） */
function primaryLightFrom(hex: string): string {
  const rgb = hexToRgb(hex)
  if (!rgb) return '#8a82a6'
  const hsl = rgbToHsl(rgb.r, rgb.g, rgb.b)
  const result = hslToRgb(hsl[0], hsl[1] * 0.55, 0.65)
  return rgbToHex(result[0], result[1], result[2])
}

/** 背景用原色的13套主题名称 */
const SOLID_BG_THEMES: string[] = [
  '长春花荧光', '琉璃葡红', '深灰绿橘', '萌绿苍粉', '青紫利灰',
  '真朱薄花', '爱马仕深灰', '牛油果灰', '克莱因蓝橙', '捣蓝清水',
  '炭黑甜酷粉', '深海奶白', '无白茶花红',
]

function useSolidBg(name: string): boolean {
  for (let i = 0; i < SOLID_BG_THEMES.length; i++) {
    if (SOLID_BG_THEMES[i] === name) return true
  }
  return false
}

export function deriveTokens(primary: string, secondary: string, themeName: string): ThemeTokens {
  const isDark = hexLightness(primary) <= 0.65

  if (isDark) {
    return {
      // 空间层（A色）— 往亮/淡雅方向
      bg: useSolidBg(themeName) ? soften(primary, 0.25) : soften(primary, 0.50),
      surface: useSolidBg(themeName) ? soften(primary, 0.15) : soften(primary, 0.35),
      glass: toRgba(primary, 0.22),
      glassBorder: toRgba(primary, 0.28),
      glassLight: toRgba(primary, 0.08),
      gradientEnd: useSolidBg(themeName) ? soften(primary, 0.10) : soften(primary, 0.20),
      // 前景层（B色）
      secondary: secondary.toUpperCase(),
      secondaryGlass: lighten(secondary, 0.08),
      secondaryLight: toRgba(secondary, 0.10),
      textPrimary: textPrimaryFrom(secondary, true),
      textSecondary: textSecondaryFrom(secondary, true),
      textMuted: textMutedFrom(secondary, true),
      // 原始色
      primary: primary.toUpperCase(),
      primaryGlass: primaryGlass(primary),
      primaryDark: primaryDarkFrom(primary),
      primaryLight: primaryLightFrom(primary),
      accentDark: accentDarkFrom(secondary),
      secondaryBg: secondaryBgFrom(secondary),
    }
  } else {
    return {
      // 空间层（A色）— 浅色模式
      bg: primary.toUpperCase(),
      surface: soften(primary, 0.10),
      glass: toRgba(primary, 0.25),
      glassBorder: toRgba(primary, 0.35),
      glassLight: toRgba(primary, 0.08),
      gradientEnd: soften(primary, 0.15),
      // 前景层（B色）
      secondary: secondary.toUpperCase(),
      secondaryGlass: lighten(secondary, 0.06),
      secondaryLight: toRgba(secondary, 0.10),
      textPrimary: textPrimaryFrom(secondary, false),
      textSecondary: textSecondaryFrom(secondary, false),
      textMuted: textMutedFrom(secondary, false),
      // 原始色
      primary: primary.toUpperCase(),
      primaryGlass: primaryGlass(primary),
      primaryDark: primaryDarkFrom(primary),
      primaryLight: primaryLightFrom(primary),
      accentDark: accentDarkFrom(secondary),
      secondaryBg: secondaryBgFrom(secondary),
    }
  }
}

export class ThemeManager {
  private static dataPreferences: preferences.Preferences | null = null

  static async init(context: Context): Promise<void> {
    ThemeManager.dataPreferences = preferences.getPreferencesSync(context, { name: STORE })
    const savedIndex = ThemeManager.dataPreferences.getSync(KEY_INDEX, 0) as number
    const idx = savedIndex >= 0 && savedIndex < THEMES.length ? savedIndex : 0
    const cfg = THEMES[idx]
    const tokens = deriveTokens(cfg.primary, cfg.secondary, cfg.name)
    AppStorage.setOrCreate('themeIndex', idx)
    AppStorage.setOrCreate('themeName', cfg.name)
    AppStorage.setOrCreate('themeTokens', tokens)
    AppStorage.setOrCreate('themePrimary', cfg.primary)
    AppStorage.setOrCreate('themeSecondary', cfg.secondary)
    console.info('[ThemeManager] init: #' + idx + ' ' + cfg.name)
  }

  static apply(index: number): void {
    if (index < 0 || index >= THEMES.length) return
    const cfg = THEMES[index]
    const tokens = deriveTokens(cfg.primary, cfg.secondary, cfg.name)
    ThemeManager.dataPreferences?.putSync(KEY_INDEX, index)
    ThemeManager.dataPreferences?.flush()
    AppStorage.set('themeIndex', index)
    AppStorage.set('themeName', cfg.name)
    AppStorage.set('themeTokens', tokens)
    AppStorage.set('themePrimary', cfg.primary)
    AppStorage.set('themeSecondary', cfg.secondary)
    console.info('[ThemeManager] apply: #' + index + ' ' + cfg.name)
  }

  static getIndex(): number {
    return AppStorage.get<number>('themeIndex') ?? 0
  }

  static getTokens(): ThemeTokens {
    return AppStorage.get<ThemeTokens>('themeTokens')!
  }

  static getConfig(): ThemeConfig {
    return THEMES[ThemeManager.getIndex()]
  }
}
