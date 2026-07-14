/**
 * 溢出笔记 — 卡片渲染引擎 CardRenderer v1.0
 * 统一的 4 层叠层卡片渲染，供 CardStudio 和 CardPreview 共用
 *
 * 架构:
 *   Layer 1 — 背景（场景图 / 纯色渐变）
 *   Layer 2 — 色罩（颜色 + 透明度）
 *   Layer 3 — 暗化 + 毛玻璃
 *   Layer 4 — 内容（标题/正文/署名，按排版模板布局）
 *
 * 模板: 经典居中 / 左对齐 / 图文混排 / 代码卡片 / 极简白
 * 尺寸: 3:4(小红书) / 9:16(抖音) / 1:1(朋友圈)
 */

import { DesignTokens as DT } from '../common/DesignTokens'
import { ThemeTokens } from '../common/ThemeManager'

// ==========================================
// 常量定义
// ==========================================

/** 卡片模式 */
export const CARD_MODE_SCENE = 0   // 场景图模式
export const CARD_MODE_SOLID = 1   // 纯色渐变模式

/** 排版模板 */
export const LAYOUT_CENTERED     = 0  // 经典居中
export const LAYOUT_LEFT_ALIGNED = 1  // 左对齐
export const LAYOUT_IMAGE_TEXT   = 2  // 图文混排
export const LAYOUT_CODE_CARD    = 3  // 代码卡片
export const LAYOUT_MINIMAL      = 4  // 极简白

/** 文字对齐 */
export const TEXT_ALIGN_LEFT   = 0
export const TEXT_ALIGN_CENTER = 1
export const TEXT_ALIGN_RIGHT  = 2

/** 渐变方向 */
export const GRADIENT_TOP_BOTTOM = 0
export const GRADIENT_LEFT_RIGHT = 1
export const GRADIENT_DIAGONAL   = 2

/** 宽高比预设 */
export const RATIO_XHS: number     = 3 / 4
export const RATIO_DOUYIN: number  = 9 / 16
export const RATIO_FRIENDS: number = 1 / 1

/** 默认色罩颜色 */
const OVERLAY_DEFAULT: string = '#67E8F9'
const DARK_LAYER_DEFAULT: string = 'rgba(26, 26, 46, 0.35)'

/**
 * 根据渐变方向常量返回渐变角度
 */
function toGradientAngle(dir: number): number {
  if (dir === GRADIENT_TOP_BOTTOM) { return 180 }
  else if (dir === GRADIENT_LEFT_RIGHT) { return 90 }
  else { return 135 }
}

/**
 * 根据对齐常量返回 ArkUI TextAlign
 */
function toTextAlign(align: number): TextAlign {
  if (align === TEXT_ALIGN_CENTER) { return TextAlign.Center }
  else if (align === TEXT_ALIGN_RIGHT) { return TextAlign.End }
  else { return TextAlign.Start }
}

/**
 * 根据数字常量返回 ArkUI FontWeight（标题用）
 */
function toTitleFontWeight(w: number): FontWeight {
  if (w === 0) { return FontWeight.Normal }
  else if (w === 2) { return FontWeight.Bolder }
  else { return FontWeight.Bold }
}

/**
 * 根据数字常量返回 ArkUI FontWeight（正文用）
 */
function toContentFontWeight(w: number): FontWeight {
  if (w === 1) { return FontWeight.Medium }
  else if (w === 2) { return FontWeight.Bold }
  else { return FontWeight.Normal }
}

// ==========================================
// CardRenderer 组件
// ==========================================

@Component
export struct CardRenderer {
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
  // ── 模式 ──
  @Prop mode: number = CARD_MODE_SCENE

  // ── Layer 1: 背景 ──
  @Prop sceneImage: ResourceStr = ''
  @Prop gradientStart: string = this.tokens.secondary
  @Prop gradientEnd: string = this.tokens.secondary
  @Prop gradientDir: number = GRADIENT_DIAGONAL

  // ── Layer 2: 色罩 ──
  @Prop overlayColor: string = OVERLAY_DEFAULT
  @Prop overlayOpacity: number = 0.3

  // ── Layer 3: 暗化 ──
  @Prop enableDarkLayer: boolean = false
  @Prop darkLayerColor: string = DARK_LAYER_DEFAULT
  @Prop enableBlur: boolean = true

  // ── Layer 4: 内容 ──
  @Prop title: string = ''
  @Prop content: string = ''
  @Prop author: string = '@SMALLLUO'
  @Prop fontSize: number = 14
  @Prop fontColor: string = this.tokens.textPrimary
  @Prop textAlign: number = TEXT_ALIGN_LEFT

  // ── 布局 ──
  @Prop cardRatio: number = RATIO_XHS
  @Prop template: number = LAYOUT_CENTERED

  // ── 文字增强（D18 新增）──
  @Prop lineHeightMultiplier: number = 1.8
  @Prop titleWeight: number = 1      // 0=Normal, 1=Bold, 2=Bolder(900)
  @Prop contentWeight: number = 0    // 0=Normal, 1=Medium, 2=Bold
  @Prop enableTextShadow: boolean = false

  // ── 截图 ID ──
  @Prop snapshotId: string = 'cardRendererSnapshot'

  // ── 磨砂玻璃模式 ──
  @Prop frostedMode: boolean = false
  @Prop scrollable: boolean = false

  // ── EXIF 数据（磨砂模式用）──
  private exifLabels: string[] = ['FOCAL', 'APERTURE', 'SHUTTER', 'ISO']
  private exifValues: string[] = ['FL 85mm', 'f/2.0', '1/320s', 'ISO 100']

  build() {
    if (this.frostedMode) {
      this.buildFrosted()
    } else {
      this.buildClassic()
    }
  }

  // ── 经典模式 ──
  @Builder buildClassic() {
    Stack() {
      // ── 卡片内容 ──
      Stack() {
        this.buildLayer1()
        if (this.mode === CARD_MODE_SCENE) { this.buildLayer2() }
        if (this.mode === CARD_MODE_SCENE && this.enableDarkLayer) { this.buildLayer3() }
        this.buildLayer4()
        // ── 顶部高光（模拟光源照射）──
        Column()
          .width('100%')
          .height('100%')
          .linearGradient({
            direction: GradientDirection.Bottom,
            colors: [
              ['rgba(255, 255, 255, 0.08)', 0.0],
              ['rgba(0, 0, 0, 0)', 0.3]
            ]
          })
          .hitTestBehavior(HitTestMode.None)
      }
      .width('100%')
      .borderRadius(DT.RADIUS_LG)
      .clip(true)
      .border({ width: 0.5, color: 'rgba(255, 255, 255, 0.15)' })
      .backgroundColor('rgba(0, 0, 0, 0.01)')
      // scrollable 模式：高度由内容决定；否则固定宽高比
      .height(this.scrollable ? undefined : 0)
      .aspectRatio(this.scrollable ? undefined : this.cardRatio)
    }
    .width('100%')
    .borderRadius(DT.RADIUS_LG)
    // 3D 阴影
    .shadow({ radius: 2, color: 'rgba(0, 0, 0, 0.2)', offsetX: 0, offsetY: 1 })
    .shadow({ radius: 8, color: 'rgba(0, 0, 0, 0.45)', offsetX: 2, offsetY: 4 })
    .shadow({ radius: 24, color: 'rgba(0, 0, 0, 0.3)', offsetX: 4, offsetY: 12 })
    .shadow({ radius: 48, color: 'rgba(0, 0, 0, 0.15)', offsetX: 0, offsetY: 20 })
    .id(this.snapshotId)
    .height(this.scrollable ? undefined : 0)
    .aspectRatio(this.scrollable ? undefined : this.cardRatio)
  }

  // ── Layer 1: 背景 ──
  @Builder buildLayer1() {
    if (this.mode === CARD_MODE_SCENE) {
      Image(this.sceneImage).width('100%').height('100%').objectFit(ImageFit.Cover)
    } else {
      Column().width('100%').height('100%').linearGradient({
        angle: toGradientAngle(this.gradientDir),
        colors: [[this.gradientStart, 0.0], [this.gradientEnd, 1.0]]
      })
    }
  }

  // ── Layer 2: 色罩 ──
  @Builder buildLayer2() {
    Column().width('100%').height('100%')
      .backgroundColor(this.overlayColor).opacity(this.overlayOpacity)
  }

  // ── Layer 3: 暗化 + 毛玻璃 ──
  @Builder buildLayer3() {
    Column().width('100%').height('100%')
      .backgroundColor(this.darkLayerColor)
      .backgroundBlurStyle(BlurStyle.BACKGROUND_REGULAR, { scale: 2.0 })
  }

  // ── Layer 4: 内容 ──
  @Builder buildLayer4() {
    if (this.template === LAYOUT_LEFT_ALIGNED) { this.buildLeftAligned() }
    else if (this.template === LAYOUT_IMAGE_TEXT) { this.buildImageText() }
    else if (this.template === LAYOUT_CODE_CARD) { this.buildCodeCard() }
    else if (this.template === LAYOUT_MINIMAL) { this.buildMinimal() }
    else { this.buildCentered() }
  }

  // ── 模板 0: 经典居中 ──
  @Builder buildCentered() {
    Column() {
      Text(this.title).fontSize(this.fontSize + 6).fontWeight(toTitleFontWeight(this.titleWeight))
        .fontColor(this.fontColor).textAlign(toTextAlign(this.textAlign)).width('100%')
        .shadow(this.enableTextShadow ? { radius: 4, color: 'rgba(0, 0, 0, 0.6)', offsetX: 1, offsetY: 2 } : undefined)
      Blank().height(12)
      Scroll() {
        Text(this.content).fontSize(this.fontSize).fontColor(this.fontColor)
          .fontWeight(toContentFontWeight(this.contentWeight))
          .lineHeight(this.fontSize * this.lineHeightMultiplier).textAlign(toTextAlign(this.textAlign)).width('100%')
          .shadow(this.enableTextShadow ? { radius: 3, color: 'rgba(0, 0, 0, 0.45)', offsetX: 1, offsetY: 1 } : undefined)
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      Blank().height(16)
      Text(this.author).fontSize(this.fontSize - 2).fontColor(this.fontColor)
        .opacity(0.6).fontStyle(FontStyle.Italic).textAlign(TextAlign.Center).width('100%')
    }.width('100%').height('100%').padding(24)
  }

  // ── 模板 1: 左对齐 ──
  @Builder buildLeftAligned() {
    Column() {
      Text(this.title).fontSize(this.fontSize + 6).fontWeight(toTitleFontWeight(this.titleWeight))
        .fontColor(this.fontColor).textAlign(toTextAlign(this.textAlign)).width('100%')
        .shadow(this.enableTextShadow ? { radius: 4, color: 'rgba(0, 0, 0, 0.6)', offsetX: 1, offsetY: 2 } : undefined)
      Blank().height(12)
      Scroll() {
        Text(this.content).fontSize(this.fontSize).fontColor(this.fontColor)
          .fontWeight(toContentFontWeight(this.contentWeight))
          .lineHeight(this.fontSize * this.lineHeightMultiplier).textAlign(toTextAlign(this.textAlign)).width('100%')
          .shadow(this.enableTextShadow ? { radius: 3, color: 'rgba(0, 0, 0, 0.45)', offsetX: 1, offsetY: 1 } : undefined)
      }
      .width('100%').layoutWeight(1).scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
      Row() {
        Blank()
        Text(this.author).fontSize(this.fontSize - 2).fontColor(this.fontColor)
          .opacity(0.6).fontStyle(FontStyle.Italic)
      }.width('100%').margin({ top: 12 })
    }.width('100%').height('100%').padding(24)
  }

  // ── 模板 2: 图文混排 ──
  @Builder buildImageText() {
    Column() {
      Column().width('100%').height(80).justifyContent(FlexAlign.Center)
        .borderRadius(DT.RADIUS_MD).backgroundColor('rgba(255, 255, 255, 0.06)')
        .margin({ bottom: 20 })
      Text(this.title).fontSize(this.fontSize + 6).fontWeight(toTitleFontWeight(this.titleWeight))
        .fontColor(this.fontColor).textAlign(toTextAlign(this.textAlign)).width('100%')
        .shadow(this.enableTextShadow ? { radius: 4, color: 'rgba(0, 0, 0, 0.6)', offsetX: 1, offsetY: 2 } : undefined)
      Blank().height(10)
      Scroll() {
        Text(this.content).fontSize(this.fontSize).fontColor(this.fontColor)
          .fontWeight(toContentFontWeight(this.contentWeight))
          .lineHeight(this.fontSize * this.lineHeightMultiplier).textAlign(toTextAlign(this.textAlign)).width('100%')
          .shadow(this.enableTextShadow ? { radius: 3, color: 'rgba(0, 0, 0, 0.45)', offsetX: 1, offsetY: 1 } : undefined)
      }
      .width('100%').layoutWeight(1).scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
      Text(this.author).fontSize(this.fontSize - 2).fontColor(this.fontColor)
        .opacity(0.6).fontStyle(FontStyle.Italic).textAlign(TextAlign.Center).width('100%')
    }.width('100%').height('100%').padding(24)
  }

  // ── 模板 3: 代码卡片 ──
  @Builder buildCodeCard() {
    Column() {
      Text(this.title).fontSize(this.fontSize + 6).fontWeight(toTitleFontWeight(this.titleWeight))
        .fontColor(this.fontColor).textAlign(toTextAlign(this.textAlign)).width('100%')
        .shadow(this.enableTextShadow ? { radius: 4, color: 'rgba(0, 0, 0, 0.6)', offsetX: 1, offsetY: 2 } : undefined)
      Blank().height(16)
      Scroll() {
        Column() {
          Text(this.content).fontSize(this.fontSize - 1).fontColor(this.fontColor)
            .fontFamily('monospace').fontWeight(toContentFontWeight(this.contentWeight))
            .lineHeight(this.fontSize * this.lineHeightMultiplier).width('100%')
        }.width('100%').padding(16)
      }
      .width('100%').layoutWeight(1).scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
      .borderRadius(DT.RADIUS_SM).backgroundColor('rgba(45, 43, 72, 0.6)')
      Row() {
        Blank()
        Text(this.author).fontSize(this.fontSize - 2).fontColor(this.fontColor)
          .opacity(0.6).fontStyle(FontStyle.Italic)
      }.width('100%').margin({ top: 12 })
    }.width('100%').height('100%').padding(24)
  }

  // ── 模板 4: 极简白 ──
  @Builder buildMinimal() {
    Column() {
      Text(this.title).fontSize(this.fontSize + 8).fontWeight(toTitleFontWeight(this.titleWeight))
        .fontColor(this.fontColor).textAlign(toTextAlign(this.textAlign)).width('100%')
        .shadow(this.enableTextShadow ? { radius: 4, color: 'rgba(0, 0, 0, 0.6)', offsetX: 1, offsetY: 2 } : undefined)
      Blank().height(8)
      Row().width(40).height(2).borderRadius(1).backgroundColor(this.overlayColor)
      Blank().height(16)
      Scroll() {
        Text(this.content).fontSize(this.fontSize).fontColor(this.fontColor)
          .fontWeight(toContentFontWeight(this.contentWeight))
          .opacity(0.7).lineHeight(this.fontSize * this.lineHeightMultiplier).textAlign(toTextAlign(this.textAlign)).width('100%')
          .shadow(this.enableTextShadow ? { radius: 3, color: 'rgba(0, 0, 0, 0.45)', offsetX: 1, offsetY: 1 } : undefined)
      }
      .width('100%').layoutWeight(1).scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
      Text(this.author).fontSize(this.fontSize - 2).fontColor(this.fontColor)
        .opacity(0.4).fontStyle(FontStyle.Italic).textAlign(TextAlign.Center).width('100%')
        .margin({ bottom: 24 })
    }.width('100%').height('100%').padding({ left: 32, right: 32, top: 24, bottom: 0 })
  }

  // ========================================
  // 磨砂玻璃模式（frostedMode = true）
  // ========================================

  @Builder buildFrosted() {
    Stack({ alignContent: Alignment.Center }) {
      // Layer 0: 背景模糊
      Image(this.sceneImage)
        .width('130%').height('130%')
        .objectFit(ImageFit.Cover)
        .scale({ x: 1.2, y: 1.2 })
        .blur(60).saturate(1.2)
        .position({ x: '-15%', y: '-15%' })

      // Layer 1: 冷色调覆盖
      Column().width('100%').height('100%')
        .backgroundColor(this.overlayColor)
        .blendMode(BlendMode.SOFT_LIGHT, BlendApplyType.OFFSCREEN)

      // Layer 2: 暗角蒙版
      Image($rawfile('mask/vignette.png'))
        .width('100%').height('100%')
        .objectFit(ImageFit.Fill)
        .hitTestBehavior(HitTestMode.None)

      // Layer 3: 磨砂玻璃卡片
      Stack({ alignContent: Alignment.TopStart }) {
        // 3a: 卡片底色 + 毛玻璃
        Column().width('100%').height('100%')
          .linearGradient({
            angle: 135,
            colors: [['rgba(230, 240, 255, 0.18)', 0.0], ['rgba(255, 255, 255, 0.06)', 1.0]]
          })
          .backgroundBlurStyle(BlurStyle.BACKGROUND_ULTRA_THICK, { scale: 2.0 })
          .saturate(1.8).borderRadius(DT.RADIUS_LG)
          .border({ width: 1, color: 'rgba(255, 255, 255, 0.35)' })

        // 3b: 内高光 + 厚度感
        Column().width('100%').height('100%')
          .linearGradient({
            direction: GradientDirection.Bottom,
            colors: [
              ['rgba(255, 255, 255, 0.12)', 0.0],
              ['rgba(0, 0, 0, 0)', 0.3],
              ['rgba(0, 0, 0, 0)', 0.8],
              ['rgba(0, 0, 0, 0.05)', 1.0]
            ]
          }).borderRadius(DT.RADIUS_LG).hitTestBehavior(HitTestMode.None)

        // 3c: 对角光效
        Column().width('100%').height('100%')
          .linearGradient({
            angle: 135,
            colors: [
              ['rgba(255, 255, 255, 0.08)', 0.0],
              ['rgba(0, 0, 0, 0)', 0.4],
              ['rgba(0, 0, 0, 0.02)', 1.0]
            ]
          }).borderRadius(DT.RADIUS_LG).hitTestBehavior(HitTestMode.None)

        // 3d: 内容区
        this.buildFrostedContent()
      }
      .width('90%').aspectRatio(this.cardRatio)
      .borderRadius(DT.RADIUS_LG)
      .shadow({ radius: 48, color: 'rgba(0, 0, 0, 0.15)', offsetY: 24 })
      .id(this.snapshotId)

      // Layer 4: 底部水印
      Text('Overflow AI').fontSize(11).fontWeight(FontWeight.Medium)
        .fontColor('rgba(255, 255, 255, 0.12)').letterSpacing(2)
        .position({ x: '50%', y: '94%' }).translate({ x: '-50%', y: 0 })
    }
    .width('100%').height(0).aspectRatio(this.cardRatio)
    .borderRadius(DT.RADIUS_LG).clip(true)
  }

  @Builder buildFrostedContent() {
    Stack({ alignContent: Alignment.BottomStart }) {
      // Layer A: 图片背景
      Image(this.sceneImage)
        .width('100%').height('100%')
        .objectFit(ImageFit.Cover)

      // Layer B: 暗化层
      Column()
        .width('100%').height('100%')
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: [
            ['rgba(0, 0, 0, 0.1)', 0.0],
            ['rgba(0, 0, 0, 0.0)', 0.4],
            ['rgba(0, 0, 0, 0.3)', 1.0]
          ]
        })

      // Layer C: 文字内容
      Column() {
        Text(this.title).fontSize(20).fontWeight(FontWeight.Bold)
          .fontColor(this.fontColor).width('100%')

        Row().width(40).height(1).backgroundColor('rgba(255, 255, 255, 0.2)')
          .margin({ top: 6, bottom: 10 })

        Scroll() {
          Text(this.content).fontSize(14)
            .fontColor('rgba(220, 230, 240, 0.78)').lineHeight(22)
            .width('100%')
        }
        .width('100%')
        .height(this.getFrostedContentHeight())
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)

        if (this.author.length > 0) {
          Text(this.author).fontSize(12)
            .fontColor('rgba(255, 255, 255, 0.4)').fontStyle(FontStyle.Italic)
            .margin({ top: 8 }).width('100%').textAlign(TextAlign.End)
        }

        this.buildExifBar()
      }
      .width('100%').height('100%')
      .padding({ left: 20, right: 20, top: 20, bottom: 18 })
    }
    .width('100%').height('100%')
  }

  // 计算 frosted 模式内容区 Scroll 高度
  getFrostedContentHeight(): number {
    const cardW: number = 360 * 0.9
    const cardH: number = cardW / this.cardRatio
    const authorH: number = this.author.length > 0 ? 28 : 0
    const titleH: number = 28
    const dividerH: number = 17
    const exifH: number = 43
    const topPad: number = 20
    const bottomPad: number = 18
    return Math.max(60, cardH - topPad - bottomPad - titleH - dividerH - authorH - exifH)
  }

  @Builder buildExifBar() {
    Row() {
      ForEach(this.exifLabels, (label: string, index: number) => {
        Column() {
          Text(label).fontSize(10).fontWeight(FontWeight.Medium)
            .fontColor('rgba(255, 255, 255, 0.45)').letterSpacing(1.5)
            .textCase(TextCase.UpperCase)
          Text(this.exifValues[index]).fontSize(13).fontWeight(FontWeight.Normal)
            .fontColor('rgba(255, 255, 255, 0.88)').fontFamily('monospace').margin({ top: 4 })
        }
        .layoutWeight(1).alignItems(HorizontalAlign.Center)

        if (index < this.exifLabels.length - 1) {
          Column().width(1).height('55%')
            .backgroundColor('rgba(255, 255, 255, 0.08)').alignSelf(ItemAlign.Center)
        }
      })
    }
    .width('100%').padding({ top: 14 })
    .border({ width: { top: 1 }, color: 'rgba(255, 255, 255, 0.08)' })
    .margin({ top: 2 })
  }
}
