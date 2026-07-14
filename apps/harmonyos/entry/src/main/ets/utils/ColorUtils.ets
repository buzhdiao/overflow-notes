/**
 * 溢出笔记 — 颜色工具库 ColorUtils v1.0
 * RGB ↔ HSL ↔ Hex 转换 + 色阶生成算法
 * 移植自 v0 调色盘项目，适配 ArkTS 静态类型
 *
 * 支持三种算法曲线: Tailwind CSS / Material Design / Custom
 * 支持动态色阶数量（3~15 级）
 * 支持对比度偏移（-1.0 ~ +1.0）
 */

// =============================================
// 类型定义
// =============================================

export interface RgbColor {
  r: number
  g: number
  b: number
}

export interface ShadeTarget {
  shade: number
  targetL: number
}

export interface ShadeResult {
  shade: number
  hex: string
  r: number
  g: number
  b: number
  isLight: boolean
}

// =============================================
// 基础工具函数
// =============================================

/** 将数值限制在 [lo, hi] 范围内 */
export function clamp(v: number, lo: number, hi: number): number {
  return Math.min(hi, Math.max(lo, v))
}

/** RGB → Hex 字符串，如 "#7424D1" */
export function rgbToHex(r: number, g: number, b: number): string {
  const rr = Math.round(clamp(r, 0, 255))
  const gg = Math.round(clamp(g, 0, 255))
  const bb = Math.round(clamp(b, 0, 255))
  return '#' +
    rr.toString(16).padStart(2, '0').toUpperCase() +
    gg.toString(16).padStart(2, '0').toUpperCase() +
    bb.toString(16).padStart(2, '0').toUpperCase()
}

/** Hex 字符串 → RGB 对象，支持 3 位和 6 位 Hex，解析失败返回 null */
export function hexToRgb(hex: string): RgbColor | null {
  let c = hex.replace(/^#/, '').trim()
  if (c.length === 3) {
    c = c[0] + c[0] + c[1] + c[1] + c[2] + c[2]
  }
  if (!/^[0-9A-Fa-f]{6}$/.test(c)) {
    return null
  }
  return {
    r: parseInt(c.slice(0, 2), 16),
    g: parseInt(c.slice(2, 4), 16),
    b: parseInt(c.slice(4, 6), 16)
  }
}

// =============================================
// HSL 色彩空间转换
// =============================================

/** RGB (0-255) → HSL: h∈[0,360), s∈[0,1], l∈[0,1] */
export function rgbToHsl(r: number, g: number, b: number): number[] {
  let rr = r / 255
  let gg = g / 255
  let bb = b / 255
  const mx = Math.max(rr, gg, bb)
  const mn = Math.min(rr, gg, bb)
  let h = 0
  let s = 0
  const l = (mx + mn) / 2

  if (mx !== mn) {
    const d = mx - mn
    s = l > 0.5 ? d / (2 - mx - mn) : d / (mx + mn)
    if (mx === rr) {
      h = ((gg - bb) / d + (gg < bb ? 6 : 0)) / 6
    } else if (mx === gg) {
      h = ((bb - rr) / d + 2) / 6
    } else {
      h = ((rr - gg) / d + 4) / 6
    }
  }
  return [h * 360, s, l]
}

/** HSL → RGB (0-255)，返回 [r, g, b] */
export function hslToRgb(h: number, s: number, l: number): number[] {
  h = h / 360
  let r: number
  let g: number
  let b: number

  if (s === 0) {
    const v = Math.round(l * 255)
    return [v, v, v]
  }

  const hue2rgb = (p: number, q: number, t: number): number => {
    if (t < 0) { t += 1 }
    if (t > 1) { t -= 1 }
    if (t < 1 / 6) { return p + (q - p) * 6 * t }
    if (t < 1 / 2) { return q }
    if (t < 2 / 3) { return p + (q - p) * (2 / 3 - t) * 6 }
    return p
  }

  const q = l < 0.5 ? l * (1 + s) : l + s - l * s
  const p = 2 * l - q
  r = hue2rgb(p, q, h + 1 / 3)
  g = hue2rgb(p, q, h)
  b = hue2rgb(p, q, h - 1 / 3)

  return [
    Math.round(clamp(r * 255, 0, 255)),
    Math.round(clamp(g * 255, 0, 255)),
    Math.round(clamp(b * 255, 0, 255))
  ]
}

// =============================================
// 色阶生成算法
// =============================================

/** Tailwind CSS 色阶亮度映射 */
export const TAILWIND_SHADES: ShadeTarget[] = [
  { shade: 50, targetL: 0.97 },
  { shade: 100, targetL: 0.93 },
  { shade: 200, targetL: 0.86 },
  { shade: 300, targetL: 0.76 },
  { shade: 400, targetL: 0.64 },
  { shade: 500, targetL: 0.50 },
  { shade: 600, targetL: 0.41 },
  { shade: 700, targetL: 0.33 },
  { shade: 800, targetL: 0.25 },
  { shade: 900, targetL: 0.17 },
  { shade: 950, targetL: 0.10 }
]

/** Material Design 色阶亮度映射 */
export const MATERIAL_SHADES: ShadeTarget[] = [
  { shade: 0, targetL: 0.99 },
  { shade: 10, targetL: 0.95 },
  { shade: 20, targetL: 0.90 },
  { shade: 30, targetL: 0.82 },
  { shade: 40, targetL: 0.72 },
  { shade: 50, targetL: 0.60 },
  { shade: 60, targetL: 0.48 },
  { shade: 70, targetL: 0.38 },
  { shade: 80, targetL: 0.28 },
  { shade: 90, targetL: 0.18 },
  { shade: 99, targetL: 0.08 }
]

/** Custom 自定义色阶亮度映射 */
export const CUSTOM_SHADES: ShadeTarget[] = [
  { shade: 50, targetL: 0.98 },
  { shade: 100, targetL: 0.95 },
  { shade: 200, targetL: 0.88 },
  { shade: 300, targetL: 0.78 },
  { shade: 400, targetL: 0.62 },
  { shade: 500, targetL: 0.48 },
  { shade: 600, targetL: 0.38 },
  { shade: 700, targetL: 0.28 },
  { shade: 800, targetL: 0.18 },
  { shade: 900, targetL: 0.12 },
  { shade: 950, targetL: 0.05 }
]

/** 根据算法名称获取色阶池 */
export function getShadePool(algorithm: string): ShadeTarget[] {
  if (algorithm === 'material') { return MATERIAL_SHADES }
  if (algorithm === 'custom') { return CUSTOM_SHADES }
  return TAILWIND_SHADES
}

/**
 * 从色阶池中均匀选取 count 个色阶
 * 当 count < 池大小时，用线性插值选取最接近的色阶
 */
export function selectFromPool(pool: ShadeTarget[], count: number): ShadeTarget[] {
  if (count >= pool.length) { return pool }
  if (count <= 1) { return [pool[Math.floor(pool.length / 2)]] }
  const step = (pool.length - 1) / (count - 1)
  const result: ShadeTarget[] = []
  for (let i = 0; i < count; i++) {
    result.push(pool[Math.round(i * step)])
  }
  return result
}

/**
 * 生成完整色阶
 *
 * 算法：
 *   1. 将主色 RGB → HSL
 *   2. 根据算法和色阶数量从池中选取目标亮度
 *   3. 应用对比度偏移
 *   4. 对极端亮度轻微去饱和（更自然）
 *   5. 转回 RGB → Hex
 *
 * @param r 主色 R (0-255)
 * @param g 主色 G (0-255)
 * @param b 主色 B (0-255)
 * @param contrastShift 对比度偏移 (-1.0 ~ +1.0)
 * @param shadeCount 色阶数量 (3~15)
 * @param algorithm 算法名称: 'tailwind' | 'material' | 'custom'
 */
export function generatePalette(
  r: number,
  g: number,
  b: number,
  contrastShift: number,
  shadeCount: number,
  algorithm: string
): ShadeResult[] {
  const hsl = rgbToHsl(r, g, b)
  const hue = hsl[0]
  const sat = hsl[1]

  const pool = getShadePool(algorithm)
  const selected = selectFromPool(pool, shadeCount)

  const result: ShadeResult[] = []
  for (let i = 0; i < selected.length; i++) {
    const target = selected[i]
    const L = clamp(target.targetL + contrastShift, 0.02, 0.98)
    const distFromMid = Math.abs(L - 0.5) / 0.5
    const S = clamp(sat * (1 - distFromMid * 0.12), 0, 1)
    const rgbArr = hslToRgb(hue, S, L)
    const sr = rgbArr[0]
    const sg = rgbArr[1]
    const sb = rgbArr[2]

    result.push({
      shade: target.shade,
      hex: rgbToHex(sr, sg, sb),
      r: sr,
      g: sg,
      b: sb,
      isLight: L > 0.65
    })
  }
  return result
}

/**
 * 根据 HSL 色相获取颜色名称
 * 用于调色盘标题显示
 */
export function getColorName(r: number, g: number, b: number): string {
  const hsl = rgbToHsl(r, g, b)
  const h = hsl[0]
  const s = hsl[1]
  const l = hsl[2]

  if (s < 0.08) {
    if (l > 0.9) { return 'White' }
    if (l < 0.1) { return 'Black' }
    return 'Gray'
  }
  if (h < 15) { return 'Red' }
  if (h < 33) { return 'Orange' }
  if (h < 48) { return 'Amber' }
  if (h < 65) { return 'Yellow' }
  if (h < 80) { return 'Lime' }
  if (h < 160) { return 'Green' }
  if (h < 185) { return 'Teal' }
  if (h < 205) { return 'Cyan' }
  if (h < 250) { return 'Blue' }
  if (h < 270) { return 'Indigo' }
  if (h < 290) { return 'Violet' }
  if (h < 320) { return 'Magenta' }
  if (h < 345) { return 'Rose' }
  return 'Red'
}

/**
 * 构建 SVG 色板字符串（用于导出）
 * 动态宽度根据色阶数量调整
 */
export function buildSvgPalette(shades: ShadeResult[], name: string): string {
  const cw = 58
  const ch = 78
  const gap = 6
  const pad = 16
  const th = 28
  const n = shades.length
  const tw = pad * 2 + n * cw + (n - 1) * gap
  const tht = pad + th + ch + pad

  let svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${tw}" height="${tht}" viewBox="0 0 ${tw} ${tht}">\n`
  svg += `  <rect width="${tw}" height="${tht}" fill="#f8f9fa" rx="12"/>\n`
  svg += `  <text x="${pad}" y="${pad + 16}" font-family="system-ui" font-size="13" font-weight="600" fill="#111827">${name}</text>\n`

  for (let i = 0; i < shades.length; i++) {
    const s = shades[i]
    const x = pad + i * (cw + gap)
    const y = pad + th
    const tc = s.isLight ? '#6b7280' : '#ffffff'
    svg += `  <rect x="${x}" y="${y}" width="${cw}" height="${ch}" fill="${s.hex}" rx="8"/>\n`
    svg += `  <text x="${x + cw / 2}" y="${y + 18}" text-anchor="middle" font-family="system-ui" font-size="10" font-weight="500" fill="${tc}">${s.shade}</text>\n`
    svg += `  <text x="${x + cw / 2}" y="${y + ch - 10}" text-anchor="middle" font-family="monospace" font-size="9" fill="${tc}">${s.hex}</text>\n`
  }

  svg += '</svg>'
  return svg
}
