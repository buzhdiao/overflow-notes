/**
 * 溢出笔记 — 模板注册表
 * Week 3 D15: 配置驱动的模板管理
 *
 * 注意：$rawfile 场景图资源保留在 CardStudioPage 中
 * 此文件只管理模板元数据 + 用户收藏/使用记录
 *
 * 用途：
 * - 模板分类筛选（场景/渐变/图案）
 * - 收藏功能
 * - 最近使用记录
 * - 搜索
 */

import {
  CardTemplateConfig,
  CardTemplate,
  TemplateUserData,
  TemplateCategory,
  createDefaultUserData
} from './CardTemplateModel'

// ==========================================
// 渐变方向常量（与 CardRenderer 一致）
// ==========================================
const GRADIENT_TOP_BOTTOM: number = 0
const GRADIENT_LEFT_RIGHT: number = 1
const GRADIENT_DIAGONAL: number = 2

// ==========================================
// 排版常量（与 CardRenderer 一致）
// ==========================================
const LAYOUT_CENTERED: number = 0
const LAYOUT_LEFT_ALIGNED: number = 1
const LAYOUT_IMAGE_TEXT: number = 2
const LAYOUT_CODE_CARD: number = 3
const LAYOUT_MINIMAL: number = 4

// ==========================================
// 预设模板配置（无 $rawfile，用 sceneImageIndex 映射）
// ==========================================

const PRESET_TEMPLATES: CardTemplateConfig[] = [
  // ── 场景图模板（10 套）──
  {
    id: 'cherry-blossom', name: '日系清新', emoji: '🌸',
    category: TemplateCategory.SCENE, sceneImageIndex: 3,
    gradientStart: '#fda4af', gradientEnd: '#fbbf24', gradientDir: GRADIENT_DIAGONAL,
    overlayColor: '#fda4af', overlayOpacity: 0.25,
    layoutIndex: LAYOUT_LEFT_ALIGNED, fontSize: 15, fontColorIndex: 0,
    tags: ['清新', '粉色', '樱花', '日系']
  },
  {
    id: 'cyber-punk', name: '赛博朋克', emoji: '🌃',
    category: TemplateCategory.SCENE, sceneImageIndex: 6,
    gradientStart: '#67e8f9', gradientEnd: '#c4b5fd', gradientDir: GRADIENT_DIAGONAL,
    overlayColor: '#67e8f9', overlayOpacity: 0.2,
    layoutIndex: LAYOUT_CODE_CARD, fontSize: 14, fontColorIndex: 3,
    tags: ['赛博', '科技', '霓虹', '代码']
  },
  {
    id: 'forest-meditation', name: '森林冥想', emoji: '🌿',
    category: TemplateCategory.SCENE, sceneImageIndex: 0,
    gradientStart: '#86efac', gradientEnd: '#2dd4bf', gradientDir: GRADIENT_TOP_BOTTOM,
    overlayColor: '#86efac', overlayOpacity: 0.2,
    layoutIndex: LAYOUT_CENTERED, fontSize: 16, fontColorIndex: 0,
    tags: ['森林', '绿色', '自然', '冥想']
  },
  {
    id: 'sunset-gentle', name: '暮色温柔', emoji: '🌅',
    category: TemplateCategory.SCENE, sceneImageIndex: 1,
    gradientStart: '#fda4af', gradientEnd: '#fbbf24', gradientDir: GRADIENT_DIAGONAL,
    overlayColor: '#fbbf24', overlayOpacity: 0.25,
    layoutIndex: LAYOUT_CENTERED, fontSize: 15, fontColorIndex: 5,
    tags: ['日落', '暖色', '温柔', '晚霞']
  },
  {
    id: 'aurora', name: '极光之境', emoji: '🌌',
    category: TemplateCategory.SCENE, sceneImageIndex: 5,
    gradientStart: '#c4b5fd', gradientEnd: '#67e8f9', gradientDir: GRADIENT_DIAGONAL,
    overlayColor: '#c4b5fd', overlayOpacity: 0.2,
    layoutIndex: LAYOUT_CENTERED, fontSize: 15, fontColorIndex: 2,
    tags: ['极光', '星空', '梦幻', '紫色']
  },
  {
    id: 'rainy-reading', name: '雨天读书', emoji: '🌧️',
    category: TemplateCategory.SCENE, sceneImageIndex: 7,
    gradientStart: '#93c5fd', gradientEnd: '#6366f1', gradientDir: GRADIENT_TOP_BOTTOM,
    overlayColor: '#93c5fd', overlayOpacity: 0.25,
    layoutIndex: LAYOUT_LEFT_ALIGNED, fontSize: 15, fontColorIndex: 0,
    tags: ['雨天', '读书', '安静', '蓝色']
  },
  {
    id: 'desert-journey', name: '沙漠孤旅', emoji: '🏜️',
    category: TemplateCategory.SCENE, sceneImageIndex: 4,
    gradientStart: '#fbbf24', gradientEnd: '#f97316', gradientDir: GRADIENT_LEFT_RIGHT,
    overlayColor: '#fbbf24', overlayOpacity: 0.3,
    layoutIndex: LAYOUT_LEFT_ALIGNED, fontSize: 16, fontColorIndex: 5,
    tags: ['沙漠', '金色', '旅行', '孤独']
  },
  {
    id: 'ocean-blue', name: '深海蓝调', emoji: '🌊',
    category: TemplateCategory.SCENE, sceneImageIndex: 2,
    gradientStart: '#93c5fd', gradientEnd: '#6366f1', gradientDir: GRADIENT_TOP_BOTTOM,
    overlayColor: '#93c5fd', overlayOpacity: 0.25,
    layoutIndex: LAYOUT_CENTERED, fontSize: 14, fontColorIndex: 3,
    tags: ['海洋', '蓝色', '深邃', '宁静']
  },
  {
    id: 'autumn-leaves', name: '秋意浓', emoji: '🍂',
    category: TemplateCategory.SCENE, sceneImageIndex: 8,
    gradientStart: '#fda4af', gradientEnd: '#fbbf24', gradientDir: GRADIENT_DIAGONAL,
    overlayColor: '#f97316', overlayOpacity: 0.25,
    layoutIndex: LAYOUT_IMAGE_TEXT, fontSize: 15, fontColorIndex: 0,
    tags: ['秋天', '落叶', '暖色', '橙色']
  },
  {
    id: 'snow-mountain', name: '雪山', emoji: '🏔️',
    category: TemplateCategory.SCENE, sceneImageIndex: 9,
    gradientStart: '#93c5fd', gradientEnd: '#e0e7ff', gradientDir: GRADIENT_TOP_BOTTOM,
    overlayColor: '#93c5fd', overlayOpacity: 0.15,
    layoutIndex: LAYOUT_CENTERED, fontSize: 16, fontColorIndex: 0,
    tags: ['雪山', '白色', '冬天', '纯净']
  },

  // ── AI 生成版模板（7 套）──
  {
    id: 'cherry-blossom-ai', name: '樱花物语', emoji: '🌸',
    category: TemplateCategory.SCENE, sceneImageIndex: 10,
    gradientStart: '#fda4af', gradientEnd: '#fbbf24', gradientDir: GRADIENT_DIAGONAL,
    overlayColor: '#fda4af', overlayOpacity: 0.15,
    layoutIndex: LAYOUT_CENTERED, fontSize: 16, fontColorIndex: 0,
    tags: ['AI', '樱花', '粉色', '物语']
  },
  {
    id: 'neon-city-ai', name: '霓虹都市', emoji: '🌃',
    category: TemplateCategory.SCENE, sceneImageIndex: 11,
    gradientStart: '#67e8f9', gradientEnd: '#c4b5fd', gradientDir: GRADIENT_DIAGONAL,
    overlayColor: '#67e8f9', overlayOpacity: 0.15,
    layoutIndex: LAYOUT_CODE_CARD, fontSize: 14, fontColorIndex: 3,
    tags: ['AI', '霓虹', '都市', '夜景']
  },
  {
    id: 'forest-light-ai', name: '林间晨光', emoji: '🌿',
    category: TemplateCategory.SCENE, sceneImageIndex: 12,
    gradientStart: '#86efac', gradientEnd: '#2dd4bf', gradientDir: GRADIENT_TOP_BOTTOM,
    overlayColor: '#86efac', overlayOpacity: 0.15,
    layoutIndex: LAYOUT_CENTERED, fontSize: 16, fontColorIndex: 0,
    tags: ['AI', '森林', '晨光', '绿色']
  },
  {
    id: 'sunset-ai', name: '天际晚霞', emoji: '🌅',
    category: TemplateCategory.SCENE, sceneImageIndex: 13,
    gradientStart: '#fda4af', gradientEnd: '#fbbf24', gradientDir: GRADIENT_DIAGONAL,
    overlayColor: '#fbbf24', overlayOpacity: 0.15,
    layoutIndex: LAYOUT_LEFT_ALIGNED, fontSize: 15, fontColorIndex: 5,
    tags: ['AI', '晚霞', '天际', '暖色']
  },
  {
    id: 'aurora-ai', name: '星空极光', emoji: '🌌',
    category: TemplateCategory.SCENE, sceneImageIndex: 14,
    gradientStart: '#c4b5fd', gradientEnd: '#67e8f9', gradientDir: GRADIENT_DIAGONAL,
    overlayColor: '#c4b5fd', overlayOpacity: 0.15,
    layoutIndex: LAYOUT_CENTERED, fontSize: 15, fontColorIndex: 2,
    tags: ['AI', '极光', '星空', '紫色']
  },
  {
    id: 'desert-ai', name: '金沙漫漫', emoji: '🏜️',
    category: TemplateCategory.SCENE, sceneImageIndex: 15,
    gradientStart: '#fbbf24', gradientEnd: '#f97316', gradientDir: GRADIENT_LEFT_RIGHT,
    overlayColor: '#fbbf24', overlayOpacity: 0.2,
    layoutIndex: LAYOUT_LEFT_ALIGNED, fontSize: 16, fontColorIndex: 5,
    tags: ['AI', '沙漠', '金色', '辽阔']
  },
  {
    id: 'rain-ai', name: '窗前听雨', emoji: '🌧️',
    category: TemplateCategory.SCENE, sceneImageIndex: 16,
    gradientStart: '#93c5fd', gradientEnd: '#6366f1', gradientDir: GRADIENT_TOP_BOTTOM,
    overlayColor: '#93c5fd', overlayOpacity: 0.15,
    layoutIndex: LAYOUT_LEFT_ALIGNED, fontSize: 15, fontColorIndex: 0,
    tags: ['AI', '雨天', '窗前', '安静']
  },

  // ── CSS 图案模板（4 套）──
  {
    id: 'wave-pattern', name: '迷幻波浪', emoji: '🌊',
    category: TemplateCategory.PATTERN, sceneImageIndex: 17,
    gradientStart: '#f8b195', gradientEnd: '#fda4af', gradientDir: GRADIENT_DIAGONAL,
    overlayColor: '#f8b195', overlayOpacity: 0.2,
    layoutIndex: LAYOUT_CENTERED, fontSize: 16, fontColorIndex: 0,
    tags: ['图案', '波浪', '迷幻', '粉色']
  },
  {
    id: 'cube-pattern', name: '暗黑立方', emoji: '🧊',
    category: TemplateCategory.PATTERN, sceneImageIndex: 18,
    gradientStart: '#4e4f51', gradientEnd: '#2a2a2a', gradientDir: GRADIENT_TOP_BOTTOM,
    overlayColor: '#4e4f51', overlayOpacity: 0.3,
    layoutIndex: LAYOUT_LEFT_ALIGNED, fontSize: 15, fontColorIndex: 0,
    tags: ['图案', '立方', '暗黑', '几何']
  },
  {
    id: 'tessellation-pattern', name: '紫红旋涡', emoji: '🌀',
    category: TemplateCategory.PATTERN, sceneImageIndex: 19,
    gradientStart: '#d36164', gradientEnd: '#c4b5fd', gradientDir: GRADIENT_DIAGONAL,
    overlayColor: '#d36164', overlayOpacity: 0.2,
    layoutIndex: LAYOUT_CENTERED, fontSize: 16, fontColorIndex: 0,
    tags: ['图案', '旋涡', '紫红', '几何']
  },
  {
    id: 'neon-gradient', name: '霓虹渐变', emoji: '💚',
    category: TemplateCategory.GRADIENT, sceneImageIndex: -1,
    gradientStart: '#00eff8', gradientEnd: '#02f6c1', gradientDir: GRADIENT_DIAGONAL,
    overlayColor: '#00eff8', overlayOpacity: 0.0,
    layoutIndex: LAYOUT_MINIMAL, fontSize: 16, fontColorIndex: 0,
    tags: ['渐变', '霓虹', '青色', '极简']
  },
  {
    id: 'pure-white', name: '纯白极简', emoji: '🤍',
    category: TemplateCategory.GRADIENT, sceneImageIndex: -1,
    gradientStart: '#c4b5fd', gradientEnd: '#67e8f9', gradientDir: GRADIENT_TOP_BOTTOM,
    overlayColor: '#c4b5fd', overlayOpacity: 0.0,
    layoutIndex: LAYOUT_MINIMAL, fontSize: 16, fontColorIndex: 0,
    tags: ['极简', '白色', '纯净', '留白']
  }
]

// ==========================================
// TemplateRegistry 单例
// ==========================================

export class TemplateRegistry {
  private static instance: TemplateRegistry | null = null
  private templates: CardTemplateConfig[] = []
  private userData: Map<string, TemplateUserData> = new Map()

  private constructor() {
    this.templates = PRESET_TEMPLATES
  }

  static getInstance(): TemplateRegistry {
    if (!TemplateRegistry.instance) {
      TemplateRegistry.instance = new TemplateRegistry()
    }
    return TemplateRegistry.instance
  }

  // ── 查询 ──

  getAll(): CardTemplate[] {
    return this.templates.map(t => this.mergeUserData(t))
  }

  getById(id: string): CardTemplate | undefined {
    const config = this.templates.find(t => t.id === id)
    return config ? this.mergeUserData(config) : undefined
  }

  getByCategory(cat: TemplateCategory): CardTemplate[] {
    return this.templates.filter(t => t.category === cat).map(t => this.mergeUserData(t))
  }

  getFavorites(): CardTemplate[] {
    return this.templates
      .filter(t => { const ud = this.userData.get(t.id); return ud && ud.isFavorite })
      .map(t => this.mergeUserData(t))
  }

  getRecent(limit: number = 5): CardTemplate[] {
    return this.templates
      .filter(t => { const ud = this.userData.get(t.id); return ud && ud.lastUsedTimestamp > 0 })
      .sort((a, b) => {
        const ua = this.userData.get(a.id)
        const ub = this.userData.get(b.id)
        return (ub?.lastUsedTimestamp ?? 0) - (ua?.lastUsedTimestamp ?? 0)
      })
      .slice(0, limit)
      .map(t => this.mergeUserData(t))
  }

  search(keyword: string): CardTemplate[] {
    const kw = keyword.toLowerCase()
    return this.templates
      .filter(t => {
        if (t.name.toLowerCase().includes(kw)) return true
        return t.tags.some(tag => tag.toLowerCase().includes(kw))
      })
      .map(t => this.mergeUserData(t))
  }

  // ── 操作 ──

  setFavorite(id: string, fav: boolean): void {
    const ud = this.getOrCreateUserData(id)
    ud.isFavorite = fav
    this.userData.set(id, ud)
  }

  recordUsage(id: string): void {
    const ud = this.getOrCreateUserData(id)
    ud.lastUsedTimestamp = Date.now()
    ud.useCount += 1
    this.userData.set(id, ud)
    console.info('[TemplateRegistry] Recorded usage:', id, 'count:', ud.useCount)
  }

  toggleFavorite(id: string): boolean {
    const ud = this.getOrCreateUserData(id)
    ud.isFavorite = !ud.isFavorite
    this.userData.set(id, ud)
    return ud.isFavorite
  }

  // ── 内部辅助 ──

  private getOrCreateUserData(id: string): TemplateUserData {
    let ud = this.userData.get(id)
    if (!ud) {
      ud = createDefaultUserData(id)
      this.userData.set(id, ud)
    }
    return ud
  }

  private mergeUserData(config: CardTemplateConfig): CardTemplate {
    const ud = this.userData.get(config.id)
    return {
      id: config.id,
      name: config.name,
      emoji: config.emoji,
      category: config.category,
      sceneImageIndex: config.sceneImageIndex,
      gradientStart: config.gradientStart,
      gradientEnd: config.gradientEnd,
      gradientDir: config.gradientDir,
      overlayColor: config.overlayColor,
      overlayOpacity: config.overlayOpacity,
      layoutIndex: config.layoutIndex,
      fontSize: config.fontSize,
      fontColorIndex: config.fontColorIndex,
      tags: config.tags,
      isFavorite: ud?.isFavorite ?? false,
      lastUsedTimestamp: ud?.lastUsedTimestamp ?? 0,
      useCount: ud?.useCount ?? 0
    }
  }
}
