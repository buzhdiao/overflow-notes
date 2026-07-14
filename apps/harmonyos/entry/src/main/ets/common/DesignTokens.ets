/**
 * 溢出笔记 — 设计令牌系统 DesignTokens v4.0
 *
 * 方案C：颜色属性从 AppStorage 动态读取，跟随主题切换
 * 非颜色属性（尺寸、间距、圆角等）保持静态
 */

import { ThemeTokens } from './ThemeManager'

// ── 辅助函数：从 AppStorage 读取 token，带回退值 ──
function getToken(key: string, fallback: string): string {
  const t = AppStorage.get<ThemeTokens>('themeTokens')
  if (!t) return fallback
  if (key === 'bg') return t.bg
  if (key === 'surface') return t.surface
  if (key === 'glass') return t.glass
  if (key === 'glassBorder') return t.glassBorder
  if (key === 'glassLight') return t.glassLight
  if (key === 'gradientEnd') return t.gradientEnd
  if (key === 'secondary') return t.secondary
  if (key === 'secondaryGlass') return t.secondaryGlass
  if (key === 'secondaryLight') return t.secondaryLight
  if (key === 'secondaryBg') return t.secondaryBg
  if (key === 'textPrimary') return t.textPrimary
  if (key === 'textSecondary') return t.textSecondary
  if (key === 'textMuted') return t.textMuted
  if (key === 'primary') return t.primary
  if (key === 'primaryDark') return t.primaryDark
  if (key === 'primaryLight') return t.primaryLight
  return fallback
}

export class DesignTokens {

  // ═══════════════════════════════════════
  // 语义层 — 颜色（从 AppStorage 动态读取）
  // ═══════════════════════════════════════

  // ── 背景 ──
  static get BG_BASE(): string { return getToken('bg', '#1a1a2e') }
  static get BG_SURFACE(): string { return getToken('surface', '#2d2b48') }
  static get BG_CARD(): string { return getToken('glass', '#3d3a5c') }
  static get BG_HOVER(): string { return getToken('glass', '#4a4670') }
  static get BG_INPUT(): string { return getToken('glass', '#2d2b48') }

  // ── 文字 ──
  static get TEXT_PRIMARY(): string { return getToken('textPrimary', '#f5efff') }
  static get TEXT_SECONDARY(): string { return getToken('textSecondary', '#d0c5e8') }
  static get TEXT_MUTED(): string { return getToken('textMuted', '#a89cc8') }
  static get TEXT_PLACEHOLDER(): string { return getToken('textMuted', '#8a80a8') }

  // ── 强调色 ──
  static get ACCENT_PURPLE(): string { return getToken('secondary', '#c4b5fd') }
  static get ACCENT_PURPLE_MEDIUM(): string { return getToken('secondary', '#a78bfa') }
  static get ACCENT_CYAN(): string { return getToken('secondary', '#67e8f9') }
  static get ACCENT_ROSE(): string { return getToken('secondary', '#fda4af') }
  static readonly ACCENT_SUCCESS: string = '#86efac'
  static readonly ACCENT_DANGER: string = '#fca5a5'
  static readonly ACCENT_WARNING: string = '#fbbf24'

  // ── 边框 ──
  static get BORDER_SUBTLE(): string { return getToken('glassLight', 'rgba(196, 181, 253, 0.1)') }
  static get BORDER_ACTIVE(): string { return getToken('glassBorder', 'rgba(196, 181, 253, 0.4)') }
  static get BORDER_FOCUS(): string { return getToken('secondaryGlass', 'rgba(103, 232, 249, 0.5)') }

  // ── 渐变 ──
  static get GRADIENT_HERO_START(): string { return getToken('bg', '#c4b5fd') }
  static get GRADIENT_HERO_MID(): string { return getToken('surface', '#67e8f9') }
  static get GRADIENT_HERO_END(): string { return getToken('gradientEnd', '#1a1a2e') }

  // ═══════════════════════════════════════
  // 组件层（非颜色，保持静态）
  // ═══════════════════════════════════════

  // ── 首頁 Hero ──
  static readonly HERO_CIRCLE_SIZE: number = 120

  // ── TabBar ──
  static readonly TAB_HEIGHT: number = 56
  static readonly TAB_ICON_SIZE: number = 22
  static readonly TAB_ACTIVE_SCALE: number = 1.0
  static readonly TAB_INACTIVE_SCALE: number = 0.92
  static readonly TAB_PILL_WIDTH: number = 24
  static readonly TAB_PILL_HEIGHT: number = 3

  // ── 卡片 ──
  static readonly CARD_PREVIEW_SIZE: number = 180
  static readonly CARD_PREVIEW_WIDTH: number = 280
  static readonly CARD_PREVIEW_HEIGHT: number = 180

  // ── 编辑器 ──
  static readonly EDITOR_PADDING_H: number = 24
  static readonly EDITOR_LINE_HEIGHT: number = 1.6
  static readonly EDITOR_FONT_SIZE: number = 15

  // ── 音乐播放器 ──
  static readonly ALBUM_ART_SIZE: number = 240
  static readonly PROGRESS_HEIGHT: number = 4
  static readonly CONTROL_SIZE: number = 44

  // ═══════════════════════════════════════
  // 间距系统
  // ═══════════════════════════════════════

  static readonly SPACE_XS: number = 4
  static readonly SPACE_SM: number = 8
  static readonly SPACE_MD: number = 16
  static readonly SPACE_LG: number = 24
  static readonly SPACE_XL: number = 32
  static readonly SPACE_2XL: number = 48

  // ═══════════════════════════════════════
  // 圆角系统
  // ═══════════════════════════════════════

  static readonly RADIUS_XS: number = 4
  static readonly RADIUS_SM: number = 8
  static readonly RADIUS_MD: number = 12
  static readonly RADIUS_LG: number = 16
  static readonly RADIUS_FULL: number = 999

  // ═══════════════════════════════════════
  // 字体系统
  // ═══════════════════════════════════════

  static readonly FONT_HERO: number = 34
  static readonly FONT_TITLE: number = 20
  static readonly FONT_SUBTITLE: number = 16
  static readonly FONT_BODY: number = 14
  static readonly FONT_CAPTION: number = 12
  static readonly FONT_LABEL: number = 11

  // ═══════════════════════════════════════
  // 阴影系统
  // ═══════════════════════════════════════

  static readonly SHADOW_SM: ShadowOptions = {
    radius: 4,
    offsetY: 2,
    color: 'rgba(0, 0, 0, 0.15)'
  }

  static readonly SHADOW_MD: ShadowOptions = {
    radius: 12,
    offsetY: 4,
    color: 'rgba(0, 0, 0, 0.25)'
  }

  static readonly SHADOW_LG: ShadowOptions = {
    radius: 24,
    offsetY: 8,
    color: 'rgba(0, 0, 0, 0.35)'
  }

  static readonly SHADOW_GLOW: ShadowOptions = {
    radius: 12,
    offsetY: 0,
    color: 'rgba(196, 181, 253, 0.3)'
  }

  // ═══════════════════════════════════════
  // 动效系统
  // ═══════════════════════════════════════

  static readonly MOTION_FAST: number = 150
  static readonly MOTION_NORMAL: number = 300
  static readonly MOTION_SLOW: number = 500

  // ═══════════════════════════════════════
  // 不透明度
  // ═══════════════════════════════════════

  static readonly OPACITY_DISABLED: number = 0.4
  static readonly OPACITY_MUTED: number = 0.6
  static readonly OPACITY_OVERLAY: number = 0.35

  // ═══════════════════════════════════════
  // Z-Index 层级
  // ═══════════════════════════════════════

  static readonly Z_BASE: number = 0
  static readonly Z_DROPDOWN: number = 100
  static readonly Z_STICKY: number = 200
  static readonly Z_MODAL: number = 300
  static readonly Z_TOAST: number = 400

  // ═══════════════════════════════════════
  // 导出尺寸
  // ═══════════════════════════════════════

  static readonly EXPORT_XHS_W: number = 1080
  static readonly EXPORT_XHS_H: number = 1440
  static readonly EXPORT_DOUYIN_W: number = 1080
  static readonly EXPORT_DOUYIN_H: number = 1920
  static readonly EXPORT_FRIEND_W: number = 1080
  static readonly EXPORT_FRIEND_H: number = 1080
}
