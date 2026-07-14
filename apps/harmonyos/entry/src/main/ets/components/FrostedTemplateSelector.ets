/**
 * 溢出笔记 — 磨砂玻璃模板选择器
 * FrostedTemplateSelector v1.0
 *
 * 替换旧的 WebView 模板选择器
 * 原生 ArkTS 组件，显示 12 套新模板的预览和选择
 */

import { DesignTokens as DT } from '../common/DesignTokens'
import { ThemeTokens } from '../common/ThemeManager'
import { FROSTED_TEMPLATES, FrostedTemplate } from '../common/FrostedTemplates'
import {
  CardRenderer,
  CARD_MODE_SCENE,
  LAYOUT_CENTERED,
  LAYOUT_LEFT_ALIGNED,
  LAYOUT_IMAGE_TEXT,
  LAYOUT_CODE_CARD,
  LAYOUT_MINIMAL,
  RATIO_XHS
} from './CardRenderer'

// ==========================================
// 排版映射（模板名 → CardRenderer layoutIndex）
// ==========================================
function getLayoutIndex(name: string): number {
  if (name === 'City Neon') return LAYOUT_CODE_CARD
  if (name === 'Rain Window' || name === 'Desert Dunes' || name === 'Forest Road') return LAYOUT_LEFT_ALIGNED
  if (name === 'Autumn Maple') return LAYOUT_IMAGE_TEXT
  if (name === 'Butterfly Minimal') return LAYOUT_MINIMAL
  return LAYOUT_CENTERED
}

// ==========================================
// 组件
// ==========================================

@Component
export struct FrostedTemplateSelector {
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
  @Prop visible: boolean = false
  @Prop selectedIndex: number = 0
  @Prop title: string = 'The Art of Seeing'
  @Prop body: string = 'Photography is not about the camera. It\'s about the light, the moment, and the story hidden in between.'
  @Prop author: string = ''

  onConfirm: (index: number) => void = () => {}
  onFreeMode: () => void = () => {}
  onClose: () => void = () => {}

  @State currentIndex: number = 0

  aboutToAppear(): void {
    this.currentIndex = this.selectedIndex
  }

  build() {
    Stack() {
      // 背景遮罩
      Column()
        .width('100%').height('100%')
        .backgroundColor('rgba(0, 0, 0, 0.6)')
        .onClick(() => this.onClose())

      Column() {
        // 顶部栏
        this.buildTopBar()

        // 卡片预览
        this.buildCardPreview()

        // 底部缩略图
        this.buildThumbnailRow()

        // 按钮
        this.buildButtons()
      }
      .width('100%').height('100%')
      .padding({ top: 48 })
    }
    .width('100%').height('100%')
    .visibility(this.visible ? Visibility.Visible : Visibility.None)
  }

  // ── 顶部栏 ──
  @Builder buildTopBar() {
    Row() {
      // 占位，保持标题居中
      Column().width(40).height(40)

      Blank()

      Text('选择模板')
        .fontSize(18).fontWeight(FontWeight.Bold)
        .fontColor(this.tokens.textPrimary)

      Blank()

      // 占位，保持标题居中
      Column().width(40).height(40)
    }
    .width('100%')
    .padding({ left: 16, right: 16 })
    .height(48)
  }

  // ── 卡片预览 ──
  @Builder buildCardPreview() {
    Column() {
      CardRenderer({
        mode: CARD_MODE_SCENE,
        sceneImage: FROSTED_TEMPLATES[this.currentIndex].sceneImage,
        overlayColor: FROSTED_TEMPLATES[this.currentIndex].overlayColor,
        overlayOpacity: 0.25,
        template: getLayoutIndex(FROSTED_TEMPLATES[this.currentIndex].name),
        title: this.title,
        content: this.body,
        author: this.author,
        fontSize: 15,
        fontColor: this.tokens.textPrimary,
        frostedMode: true,
        snapshotId: 'templatePreviewSnapshot'
      })
      .width('75%')
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  // ── 底部缩略图横滚 ──
  @Builder buildThumbnailRow() {
    Column() {
      // 模板名称
      Text(FROSTED_TEMPLATES[this.currentIndex].name)
        .fontSize(16).fontWeight(FontWeight.Bold)
        .fontColor(this.tokens.textPrimary)
        .margin({ bottom: 12 })

      // 横滚缩略图
      Scroll() {
        Row({ space: 12 }) {
          ForEach(FROSTED_TEMPLATES, (tmpl: FrostedTemplate, index: number) => {
            Column() {
              // 缩略图
              Image(tmpl.sceneImage)
                .width(56).height(72)
                .objectFit(ImageFit.Cover)
                .borderRadius(10)
              .border({
                width: this.currentIndex === index ? 2 : 0,
                color: this.tokens.secondary
              })
              .shadow(this.currentIndex === index ? {
                radius: 8,
                color: this.tokens.primaryGlass
              } : undefined)
              .scale({ x: this.currentIndex === index ? 1.08 : 1.0, y: this.currentIndex === index ? 1.08 : 1.0 })
              .animation({ duration: 200 })
              .onClick(() => { this.currentIndex = index })

              // 名称
              Text(tmpl.name)
                .fontSize(9)
                .fontColor(this.currentIndex === index ? this.tokens.secondary : 'rgba(255, 255, 255, 0.6)')
                .margin({ top: 4 })
                .maxLines(1)
            }
            .alignItems(HorizontalAlign.Center)
          })
        }
        .padding({ left: 16, right: 16 })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
    }
    .width('100%')
    .padding({ top: 16, bottom: 8 })
    .alignItems(HorizontalAlign.Center)
  }

  // ── 按钮 ──
  @Builder buildButtons() {
    Column({ space: 10 }) {
      Button('使用此模板')
        .width('90%').height(46)
        .borderRadius(23)
        .fontSize(15).fontWeight(FontWeight.Bold)
        .fontColor(this.tokens.bg)
        .linearGradient({
          direction: GradientDirection.Right,
          colors: [[this.tokens.secondary, 0.0], [this.tokens.secondary, 1.0]]
        })
        .onClick(() => this.onConfirm(this.currentIndex))

      Button('自由组合')
        .width('90%').height(40)
        .borderRadius(12)
        .fontSize(13)
        .fontColor(this.tokens.textMuted)
        .backgroundColor(Color.Transparent)
        .border({ width: 1, color: 'rgba(196, 181, 253, 0.3)' })
        .onClick(() => this.onFreeMode())
    }
    .width('100%')
    .padding({ left: 24, right: 24, bottom: 32 })
  }
}
