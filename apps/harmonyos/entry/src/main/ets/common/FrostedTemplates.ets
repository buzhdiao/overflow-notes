/**
 * 溢出笔记 — 磨砂玻璃卡片模板数据
 * 12 套新模板，带 EXIF 摄影参数
 *
 * 替换旧的 CARD_TEMPLATES 数组
 * 图片资源放在 rawfile/scenes/ 目录
 */

// ==========================================
// EXIF 数据接口
// ==========================================

export interface ExifItem {
  label: string    // 'FOCAL', 'APERTURE', 'SHUTTER', 'ISO'
  value: string    // '85mm', 'f/2.0', '1/320s', '100'
}

// ==========================================
// 磨砂玻璃卡片模板接口
// ==========================================

export interface FrostedTemplate {
  id: number
  name: string
  emoji: string
  sceneImage: ResourceStr
  overlayColor: string    // 冷色调覆盖色（用于 blendMode SoftLight）
  exif: ExifItem[]
}

// ==========================================
// 12 套模板数据
// ==========================================

export const FROSTED_TEMPLATES: FrostedTemplate[] = [
  {
    id: 1,
    name: 'Cherry Blossom',
    emoji: '🌸',
    sceneImage: $rawfile('scenes/cherry.png'),
    overlayColor: 'rgba(180, 160, 200, 0.25)',
    exif: [
      { label: 'FOCAL', value: '85mm' },
      { label: 'APERTURE', value: 'f/2.0' },
      { label: 'SHUTTER', value: '1/320s' },
      { label: 'ISO', value: '100' }
    ]
  },
  {
    id: 2,
    name: 'City Neon',
    emoji: '🌃',
    sceneImage: $rawfile('scenes/city.png'),
    overlayColor: 'rgba(100, 140, 180, 0.25)',
    exif: [
      { label: 'FOCAL', value: '35mm' },
      { label: 'APERTURE', value: 'f/4.0' },
      { label: 'SHUTTER', value: '1/60s' },
      { label: 'ISO', value: '400' }
    ]
  },
  {
    id: 3,
    name: 'Forest Breath',
    emoji: '🌿',
    sceneImage: $rawfile('scenes/forest.png'),
    overlayColor: 'rgba(100, 140, 120, 0.25)',
    exif: [
      { label: 'FOCAL', value: '50mm' },
      { label: 'APERTURE', value: 'f/2.8' },
      { label: 'SHUTTER', value: '1/125s' },
      { label: 'ISO', value: '200' }
    ]
  },
  {
    id: 4,
    name: 'Sunset Bridge',
    emoji: '🌅',
    sceneImage: $rawfile('scenes/sunset.png'),
    overlayColor: 'rgba(140, 130, 160, 0.25)',
    exif: [
      { label: 'FOCAL', value: '24mm' },
      { label: 'APERTURE', value: 'f/8.0' },
      { label: 'SHUTTER', value: '1/250s' },
      { label: 'ISO', value: '100' }
    ]
  },
  {
    id: 5,
    name: 'Aurora',
    emoji: '🌌',
    sceneImage: $rawfile('scenes/aurora.png'),
    overlayColor: 'rgba(120, 140, 200, 0.25)',
    exif: [
      { label: 'FOCAL', value: '14mm' },
      { label: 'APERTURE', value: 'f/2.8' },
      { label: 'SHUTTER', value: '15s' },
      { label: 'ISO', value: '1600' }
    ]
  },
  {
    id: 6,
    name: 'Rain Window',
    emoji: '🌧️',
    sceneImage: $rawfile('scenes/rain.png'),
    overlayColor: 'rgba(120, 150, 190, 0.25)',
    exif: [
      { label: 'FOCAL', value: '50mm' },
      { label: 'APERTURE', value: 'f/1.8' },
      { label: 'SHUTTER', value: '1/100s' },
      { label: 'ISO', value: '400' }
    ]
  },
  {
    id: 7,
    name: 'Desert Dunes',
    emoji: '🏜️',
    sceneImage: $rawfile('scenes/desert.png'),
    overlayColor: 'rgba(160, 150, 130, 0.25)',
    exif: [
      { label: 'FOCAL', value: '70mm' },
      { label: 'APERTURE', value: 'f/11' },
      { label: 'SHUTTER', value: '1/500s' },
      { label: 'ISO', value: '100' }
    ]
  },
  {
    id: 8,
    name: 'Ocean',
    emoji: '🌊',
    sceneImage: $rawfile('scenes/ocean.png'),
    overlayColor: 'rgba(100, 140, 180, 0.25)',
    exif: [
      { label: 'FOCAL', value: '24mm' },
      { label: 'APERTURE', value: 'f/8.0' },
      { label: 'SHUTTER', value: '1/250s' },
      { label: 'ISO', value: '100' }
    ]
  },
  {
    id: 9,
    name: 'Autumn Maple',
    emoji: '🍂',
    sceneImage: $rawfile('scenes/autumn.png'),
    overlayColor: 'rgba(150, 130, 110, 0.25)',
    exif: [
      { label: 'FOCAL', value: '85mm' },
      { label: 'APERTURE', value: 'f/2.0' },
      { label: 'SHUTTER', value: '1/200s' },
      { label: 'ISO', value: '200' }
    ]
  },
  {
    id: 10,
    name: 'Mountain Peak',
    emoji: '⛰️',
    sceneImage: $rawfile('scenes/mountain.png'),
    overlayColor: 'rgba(130, 130, 170, 0.25)',
    exif: [
      { label: 'FOCAL', value: '16mm' },
      { label: 'APERTURE', value: 'f/8.0' },
      { label: 'SHUTTER', value: '1/320s' },
      { label: 'ISO', value: '100' }
    ]
  },
  {
    id: 11,
    name: 'Forest Road',
    emoji: '🛣️',
    sceneImage: $rawfile('scenes/road.png'),
    overlayColor: 'rgba(100, 140, 130, 0.25)',
    exif: [
      { label: 'FOCAL', value: '35mm' },
      { label: 'APERTURE', value: 'f/5.6' },
      { label: 'SHUTTER', value: '1/125s' },
      { label: 'ISO', value: '200' }
    ]
  },
  {
    id: 12,
    name: 'Butterfly Minimal',
    emoji: '🦋',
    sceneImage: $rawfile('scenes/butterfly.png'),
    overlayColor: 'rgba(120, 120, 140, 0.25)',
    exif: [
      { label: 'FOCAL', value: '100mm' },
      { label: 'APERTURE', value: 'f/2.8' },
      { label: 'SHUTTER', value: '1/160s' },
      { label: 'ISO', value: '100' }
    ]
  }
]
