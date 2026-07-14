/**
 * 溢出笔记 — 磨砂玻璃卡片渲染组件
 * FrostedGlassCard v1.0
 *
 * 替换旧的 CardRenderer，实现 7 层磨砂玻璃效果
 *
 * 架构:
 *   Layer 0 — 背景模糊（Image blur(60) + scale(1.2)）
 *   Layer 1 — 冷色调覆盖（blendMode SoftLight）
 *   Layer 2 — 暗角蒙版（Image 拉伸）
 *   Layer 3 — 磨砂玻璃卡片
 *     3a — 卡片底色 + backgroundBlurStyle
 *     3b — 内高光 + 厚度感（linearGradient）
 *     3c — 对角光效（linearGradient BottomEnd）
 *     3d — 内容区（品牌 + 照片 + 文字 + EXIF）
 *   Layer 4 — 底部水印
 *
 * 来源：lolo + Kimi + DeepSeek + GLM 四方整合方案
 */

import { DesignTokens as DT } from '../common/DesignTokens'
import { FrostedTemplate, ExifItem } from '../common/FrostedTemplates'
import { ThemeTokens } from '../common/ThemeManager'

// ==========================================
// 常量
// ==========================================

const BRAND_NAME: string = 'Overflow AI'
const CARD_RADIUS: number = 28
const PHOTO_RADIUS: number = 16

// ==========================================
// FrostedGlassCard 组件
// ==========================================

@Component
export struct FrostedGlassCard {
  @Prop template: FrostedTemplate
  @Prop title: string = 'The Art of Seeing'
  @Prop body: string = 'Photography is not about the camera. It\'s about the light, the moment, and the story hidden in between.'
  @Prop author: string = ''
  @Prop showWatermark: boolean = true
  @Prop enableBlur: boolean = true
  @StorageLink('themeTokens') tokens: ThemeTokens = {
    bg: '#1A1A2E', surface: '#2D2B48',
    glass: 'rgba(196,181,253,0.22)', glassBorder: 'rgba(196,181,253,0.28)',
    glassLight: 'rgba(196,181,253,0.08)', gradientEnd: '#3d3a5c',
    secondary: '#67E8F9', secondaryGlass: '#b8d4e8',
    secondaryLight: 'rgba(103,232,249,0.06)',
    textPrimary: '#F0E6FF', textMuted: '#8A82A6',
    textSecondary: '#D0C5E8',
    primary: '#C4B5FD', primaryGlass: 'rgba(196,181,253,0.25)',
    primaryDark: '#6b5fa0', primaryLight: '#a89cc8',
    accentDark: '#8b5f7a',
    secondaryBg: '#4a3f5c'
  }

  @State isEditing: boolean = false

  build() {
    Stack({ alignContent: Alignment.Center }) {

      // ===== Layer 0: 背景模糊 =====
      Image(this.template.sceneImage)
        .width('130%')
        .height('130%')
        .objectFit(ImageFit.Cover)
        .scale({ x: 1.2, y: 1.2 })
        .interpolation(ImageInterpolation.Low)
        .blur(this.enableBlur ? 60 : 0)
        .saturate(1.2)
        .position({ x: '-15%', y: '-15%' })
        .zIndex(0)

      // ===== Layer 1: 冷色调覆盖 + 混合模式 =====
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.template.overlayColor)
        .blendMode(BlendMode.SOFT_LIGHT, BlendApplyType.OFFSCREEN)
        .zIndex(1)

      // ===== Layer 2: 暗角蒙版 =====
      Image($rawfile('mask/vignette.png'))
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Fill)
        .hitTestBehavior(HitTestMode.None)
        .zIndex(2)

      // ===== Layer 3: 磨砂玻璃卡片 =====
      Stack({ alignContent: Alignment.TopStart }) {

        // 3a: 卡片底色 + 毛玻璃
        Column()
          .width('100%')
          .height('100%')
          .linearGradient({
            direction: GradientDirection.Bottom,
            angle: 135,
            colors: [
              ['rgba(230, 240, 255, 0.18)', 0.0],
              ['rgba(255, 255, 255, 0.06)', 1.0]
            ]
          })
          .backgroundBlurStyle(BlurStyle.BACKGROUND_ULTRA_THICK, { scale: 2.0 })
          .saturate(1.8)
          .borderRadius(CARD_RADIUS)
          .border({ width: 1, color: 'rgba(255, 255, 255, 0.35)' })

        // 3b: 内高光 + 厚度感（替代 inset box-shadow）
        Column()
          .width('100%')
          .height('100%')
          .linearGradient({
            direction: GradientDirection.Bottom,
            colors: [
              ['rgba(255, 255, 255, 0.12)', 0.0],
              ['rgba(0, 0, 0, 0)', 0.3],
              ['rgba(0, 0, 0, 0)', 0.8],
              ['rgba(0, 0, 0, 0.05)', 1.0]
            ]
          })
          .borderRadius(CARD_RADIUS)
          .hitTestBehavior(HitTestMode.None)

        // 3c: 对角光效（替代 ::before + ::after）
        Column()
          .width('100%')
          .height('100%')
          .linearGradient({
            direction: GradientDirection.Bottom,
            angle: 135,
            colors: [
              ['rgba(255, 255, 255, 0.08)', 0.0],
              ['rgba(0, 0, 0, 0)', 0.4],
              ['rgba(0, 0, 0, 0.02)', 1.0]
            ]
          })
          .borderRadius(CARD_RADIUS)
          .hitTestBehavior(HitTestMode.None)

        // 3d: 内容区
        this.ContentLayer()
      }
      .width('90%')
      .aspectRatio(0.75)
      .borderRadius(CARD_RADIUS)
      .shadow({
        radius: 48,
        color: 'rgba(0, 0, 0, 0.15)',
        offsetX: 0,
        offsetY: 24
      })
      .id('exportable_card')
      .zIndex(3)

      // ===== Layer 4: 底部水印 =====
      if (this.showWatermark) {
        Text(BRAND_NAME)
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor('rgba(255, 255, 255, 0.12)')
          .letterSpacing(2)
          .position({ x: '50%', y: '94%' })
          .translate({ x: '-50%', y: 0 })
          .zIndex(4)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.tokens.bg)
  }

  // ==========================================
  // 内容区
  // ==========================================

  @Builder
  ContentLayer() {
    Column() {
      // 品牌标识
      Text(BRAND_NAME)
        .fontSize(22)
        .fontWeight(FontWeight.Bold)
        .fontColor('#FAFCFF')
        .letterSpacing(3)
        .opacity(0.95)

      // 装饰分隔线
      Row()
        .width(40)
        .height(1)
        .backgroundColor('rgba(255, 255, 255, 0.2)')
        .margin({ top: 8 })

      // 照片区
      Image(this.template.sceneImage)
        .width('100%')
        .layoutWeight(1)
        .objectFit(ImageFit.Cover)
        .borderRadius(PHOTO_RADIUS)
        .margin({ top: 14 })

      // 标题
      Text(this.title)
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor('#FAFCFF')
        .margin({ top: 12 })
        .width('100%')

      // 正文
      Text(this.body)
        .fontSize(14)
        .fontColor('rgba(220, 230, 240, 0.78)')
        .lineHeight(22.4)
        .margin({ top: 6 })
        .width('100%')
        .maxLines(4)
        .textOverflow({ overflow: TextOverflow.Ellipsis })

      // 署名（如果有）
      if (this.author.length > 0) {
        Text(this.author)
          .fontSize(12)
          .fontColor('rgba(255, 255, 255, 0.4)')
          .fontStyle(FontStyle.Italic)
          .margin({ top: 8 })
          .width('100%')
          .textAlign(TextAlign.End)
      }

      // EXIF 参数栏
      this.ExifBar()
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20, top: 20, bottom: 18 })
  }

  // ==========================================
  // EXIF 参数栏
  // ==========================================

  @Builder
  ExifBar() {
    Row() {
      ForEach(this.template.exif, (item: ExifItem, index: number) => {
        Column() {
          Text(item.label)
            .fontSize(10)
            .fontWeight(FontWeight.Medium)
            .fontColor('rgba(255, 255, 255, 0.45)')
            .letterSpacing(1.5)
            .textCase(TextCase.UpperCase)
          Text(item.value)
            .fontSize(13)
            .fontWeight(FontWeight.Normal)
            .fontColor('rgba(255, 255, 255, 0.88)')
            .fontFamily('monospace')
            .margin({ top: 4 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Center)

        // 竖线分隔（最后一项不显示）
        if (index < this.template.exif.length - 1) {
          Column()
            .width(1)
            .height('55%')
            .backgroundColor('rgba(255, 255, 255, 0.08)')
            .alignSelf(ItemAlign.Center)
        }
      })
    }
    .width('100%')
    .padding({ top: 14 })
    .border({ width: { top: 1 }, color: 'rgba(255, 255, 255, 0.08)' })
    .margin({ top: 2 })
  }
}
