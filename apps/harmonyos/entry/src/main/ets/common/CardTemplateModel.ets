/**
 * 溢出笔记 — 卡片模板数据模型
 * Week 3 D15: 配置驱动的模板系统
 *
 * 注意：sceneImage（$rawfile）保留在 CardStudioPage 中
 * 此文件只存储元数据和用户操作数据
 */

// ==========================================
// 模板分类
// ==========================================

export enum TemplateCategory {
  SCENE = 'scene',
  GRADIENT = 'gradient',
  PATTERN = 'pattern'
}

export const CATEGORY_LABELS: Map<TemplateCategory, string> = new Map([
  [TemplateCategory.SCENE, '场景'],
  [TemplateCategory.GRADIENT, '渐变'],
  [TemplateCategory.PATTERN, '图案']
])

// ==========================================
// 模板配置接口（不含 $rawfile 资源）
// ==========================================

export interface CardTemplateConfig {
  id: string
  name: string
  emoji: string
  category: TemplateCategory
  sceneImageIndex: number       // 对应 CardStudioPage 的 TEMPLATES[] 索引，-1 = 纯渐变
  gradientStart: string
  gradientEnd: string
  gradientDir: number
  overlayColor: string
  overlayOpacity: number
  layoutIndex: number
  fontSize: number
  fontColorIndex: number
  tags: string[]
}

// ==========================================
// 持久化数据（用户操作产生的）
// ==========================================

export interface TemplateUserData {
  id: string
  isFavorite: boolean
  lastUsedTimestamp: number
  useCount: number
}

// ==========================================
// 完整模板数据（配置 + 用户数据）
// ==========================================

export interface CardTemplate extends CardTemplateConfig {
  isFavorite: boolean
  lastUsedTimestamp: number
  useCount: number
}

// ==========================================
// 默认用户数据
// ==========================================

export function createDefaultUserData(id: string): TemplateUserData {
  return {
    id: id,
    isFavorite: false,
    lastUsedTimestamp: 0,
    useCount: 0
  }
}
