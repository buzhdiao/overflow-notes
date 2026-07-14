﻿﻿/**
 * 溢出笔记 — 卡片工作室 v5.0
 * CardRenderer + 3 Tab 工具栏（背景/文字/尺寸）
 */

import { router, componentSnapshot, promptAction } from '@kit.ArkUI'
import { DesignTokens as DT } from '../common/DesignTokens'
import { ThemeTokens } from '../common/ThemeManager'
import { IconTokens as I } from '../common/IconTokens'
import { DatabaseHelper } from '../database/DatabaseHelper'
import { photoAccessHelper } from '@kit.MediaLibraryKit'
import { TemplateRegistry } from '../common/TemplateRegistry'
import { ExportHelper } from '../utils/ExportHelper'
import { abilityAccessCtrl } from '@kit.AbilityKit'
import {
  CardRenderer,
  CARD_MODE_SCENE,
  CARD_MODE_SOLID,
  LAYOUT_CENTERED,
  LAYOUT_LEFT_ALIGNED,
  LAYOUT_IMAGE_TEXT,
  LAYOUT_CODE_CARD,
  LAYOUT_MINIMAL,
  TEXT_ALIGN_LEFT,
  TEXT_ALIGN_CENTER,
  TEXT_ALIGN_RIGHT,
  GRADIENT_TOP_BOTTOM,
  GRADIENT_LEFT_RIGHT,
  GRADIENT_DIAGONAL,
  RATIO_XHS,
  RATIO_DOUYIN,
  RATIO_FRIENDS
} from '../components/CardRenderer'
import { FrostedTemplateSelector } from '../components/FrostedTemplateSelector'
import { NavBar } from '../components/NavBar'
import { generatePalette, rgbToHex, hexToRgb, getColorName, ShadeResult } from '../utils/ColorUtils'

interface Template { name: string; image: ResourceStr }
interface SwatchPair { color1: string; color2: string }

interface CardTemplate {
  name: string;
  emoji: string;
  sceneImage: ResourceStr;
  sceneImageIndex: number;  // 对应 TEMPLATES[] 索引，-1 表示纯渐变
  overlayColor: string;
  overlayOpacity: number;
  layoutIndex: number;
  swatchIndex: number;
  gradientDir: number;
  fontSize: number;
  fontColorIndex: number;
}

const TEMPLATES: Template[] = [
  { name: '樱花', image: $rawfile('scenes/cherry.png') },
  { name: '城市', image: $rawfile('scenes/city.png') },
  { name: '森林', image: $rawfile('scenes/forest.png') },
  { name: '日落', image: $rawfile('scenes/sunset.png') },
  { name: '极光', image: $rawfile('scenes/aurora.png') },
  { name: '雨窗', image: $rawfile('scenes/rain.png') },
  { name: '沙漠', image: $rawfile('scenes/desert.png') },
  { name: '海滩', image: $rawfile('scenes/ocean.png') },
  { name: '秋叶', image: $rawfile('scenes/autumn.png') },
  { name: '山巅', image: $rawfile('scenes/mountain.png') },
  { name: '道路', image: $rawfile('scenes/road.png') },
  { name: '蝴蝶', image: $rawfile('scenes/butterfly.png') }
]

const SWATCHES: SwatchPair[] = [
  { color1: '#c4b5fd', color2: '#67e8f9' },   // 0: 紫→青
  { color1: '#f43f5e', color2: '#fbbf24' },   // 1: 红→金
  { color1: '#1e1b4b', color2: '#f0abfc' },   // 2: 深紫→粉
  { color1: '#065f46', color2: '#fbbf24' },   // 3: 深绿→金
  { color1: '#1e293b', color2: '#67e8f9' },   // 4: 深蓝→青
  { color1: '#f472b6', color2: '#818cf8' },   // 5: 粉→靛
  { color1: '#f97316', color2: '#7c3aed' },   // 6: 橙→紫
  { color1: '#064e3b', color2: '#f43f5e' },   // 7: 绿→红
  { color1: '#312e81', color2: '#fbbf24' },   // 8: 靛→金
  { color1: '#fbbf24', color2: '#0ea5e9' },   // 9: 金→蓝
  { color1: '#164e63', color2: '#f0abfc' }    // 10: 青→粉
]

const LAYOUT_NAMES: string[] = ['经典居中', '左对齐', '图文混排', '代码卡片', '极简白']
const FONT_WEIGHT_TITLE_LABELS: string[] = ['常规', '粗体', '加粗']
const FONT_WEIGHT_CONTENT_LABELS: string[] = ['常规', '中等', '粗体']
const TAB_LABELS: string[] = ['背景', '文字', '尺寸']
const FONT_COLORS: string[] = ['#f0e6ff','#8A82A6','#c4b5fd','#67e8f9','#fda4af','#fbbf24']
const ALIGN_LABELS: string[] = ['左', '中', '右']

interface SizeOption { label: string; ratio: number; w: number; h: number; desc: string }
const SIZE_OPTIONS: SizeOption[] = [
  { label: '小红书', ratio: RATIO_XHS, w: 1080, h: 1440, desc: '3:4' },
  { label: '抖音', ratio: RATIO_DOUYIN, w: 1080, h: 1920, desc: '9:16' },
  { label: '朋友圈', ratio: RATIO_FRIENDS, w: 1080, h: 1080, desc: '1:1' }
]

const GRAD_DIR_LABELS: string[] = ['↑↓', '←→', '↗↙']
const GRAD_DIR_VALUES: number[] = [GRADIENT_TOP_BOTTOM, GRADIENT_LEFT_RIGHT, GRADIENT_DIAGONAL]

const CARD_TEMPLATES: CardTemplate[] = [
  {
    name: 'Cherry Blossom', emoji: '🌸',
    sceneImage: $rawfile('scenes/cherry.png'), sceneImageIndex: 0,
    overlayColor: 'rgba(180, 160, 200, 0.25)', overlayOpacity: 0.25,
    layoutIndex: LAYOUT_CENTERED, swatchIndex: 1, gradientDir: GRADIENT_DIAGONAL,
    fontSize: 15, fontColorIndex: 0
  },
  {
    name: 'City Neon', emoji: '🌃',
    sceneImage: $rawfile('scenes/city.png'), sceneImageIndex: 1,
    overlayColor: 'rgba(100, 140, 180, 0.25)', overlayOpacity: 0.2,
    layoutIndex: LAYOUT_CODE_CARD, swatchIndex: 0, gradientDir: GRADIENT_DIAGONAL,
    fontSize: 14, fontColorIndex: 3
  },
  {
    name: 'Forest Breath', emoji: '🌿',
    sceneImage: $rawfile('scenes/forest.png'), sceneImageIndex: 2,
    overlayColor: 'rgba(100, 140, 120, 0.25)', overlayOpacity: 0.2,
    layoutIndex: LAYOUT_CENTERED, swatchIndex: 3, gradientDir: GRADIENT_TOP_BOTTOM,
    fontSize: 16, fontColorIndex: 0
  },
  {
    name: 'Sunset Bridge', emoji: '🌅',
    sceneImage: $rawfile('scenes/sunset.png'), sceneImageIndex: 3,
    overlayColor: 'rgba(140, 130, 160, 0.25)', overlayOpacity: 0.25,
    layoutIndex: LAYOUT_CENTERED, swatchIndex: 1, gradientDir: GRADIENT_DIAGONAL,
    fontSize: 15, fontColorIndex: 5
  },
  {
    name: 'Aurora', emoji: '🌌',
    sceneImage: $rawfile('scenes/aurora.png'), sceneImageIndex: 4,
    overlayColor: 'rgba(120, 140, 200, 0.25)', overlayOpacity: 0.2,
    layoutIndex: LAYOUT_CENTERED, swatchIndex: 0, gradientDir: GRADIENT_DIAGONAL,
    fontSize: 15, fontColorIndex: 2
  },
  {
    name: 'Rain Window', emoji: '🌧️',
    sceneImage: $rawfile('scenes/rain.png'), sceneImageIndex: 5,
    overlayColor: 'rgba(120, 150, 190, 0.25)', overlayOpacity: 0.25,
    layoutIndex: LAYOUT_LEFT_ALIGNED, swatchIndex: 2, gradientDir: GRADIENT_TOP_BOTTOM,
    fontSize: 15, fontColorIndex: 0
  },
  {
    name: 'Desert Dunes', emoji: '🏜️',
    sceneImage: $rawfile('scenes/desert.png'), sceneImageIndex: 6,
    overlayColor: 'rgba(160, 150, 130, 0.25)', overlayOpacity: 0.3,
    layoutIndex: LAYOUT_LEFT_ALIGNED, swatchIndex: 1, gradientDir: GRADIENT_LEFT_RIGHT,
    fontSize: 16, fontColorIndex: 5
  },
  {
    name: 'Ocean', emoji: '🌊',
    sceneImage: $rawfile('scenes/ocean.png'), sceneImageIndex: 7,
    overlayColor: 'rgba(100, 140, 180, 0.25)', overlayOpacity: 0.25,
    layoutIndex: LAYOUT_CENTERED, swatchIndex: 2, gradientDir: GRADIENT_TOP_BOTTOM,
    fontSize: 14, fontColorIndex: 3
  },
  {
    name: 'Autumn Maple', emoji: '🍂',
    sceneImage: $rawfile('scenes/autumn.png'), sceneImageIndex: 8,
    overlayColor: 'rgba(150, 130, 110, 0.25)', overlayOpacity: 0.25,
    layoutIndex: LAYOUT_IMAGE_TEXT, swatchIndex: 1, gradientDir: GRADIENT_DIAGONAL,
    fontSize: 15, fontColorIndex: 0
  },
  {
    name: 'Mountain Peak', emoji: '⛰️',
    sceneImage: $rawfile('scenes/mountain.png'), sceneImageIndex: 9,
    overlayColor: 'rgba(130, 130, 170, 0.25)', overlayOpacity: 0.2,
    layoutIndex: LAYOUT_CENTERED, swatchIndex: 0, gradientDir: GRADIENT_DIAGONAL,
    fontSize: 15, fontColorIndex: 2
  },
  {
    name: 'Forest Road', emoji: '🛣️',
    sceneImage: $rawfile('scenes/road.png'), sceneImageIndex: 10,
    overlayColor: 'rgba(100, 140, 130, 0.25)', overlayOpacity: 0.2,
    layoutIndex: LAYOUT_LEFT_ALIGNED, swatchIndex: 3, gradientDir: GRADIENT_TOP_BOTTOM,
    fontSize: 15, fontColorIndex: 0
  },
  {
    name: 'Butterfly Minimal', emoji: '🦋',
    sceneImage: $rawfile('scenes/butterfly.png'), sceneImageIndex: 11,
    overlayColor: 'rgba(120, 120, 140, 0.25)', overlayOpacity: 0.2,
    layoutIndex: LAYOUT_MINIMAL, swatchIndex: 4, gradientDir: GRADIENT_TOP_BOTTOM,
    fontSize: 16, fontColorIndex: 0
  }
]

@Entry
@Component
struct CardStudioPage {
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
  @State templateIndex: number = 0
  @State swatchIndex: number = -1
  @State layoutIndex: number = LAYOUT_CENTERED
  @State fontSize: number = 14
  @State title: string = ''
  @State content: string = ''
  @State author: string = '@SMALLLUO'
  @State exportStatus: string = ''
  @State activeTab: number = 0
  @State sizeIndex: number = 0
  @State fontColorIndex: number = 0
  @State textAlignValue: number = TEXT_ALIGN_LEFT
  @State gradientDirValue: number = GRADIENT_DIAGONAL
  @State customColor1: string = '#c4b5fd'
  @State customColor2: string = '#67e8f9'
  @State useCustomColor: boolean = false
  @State customImageUri: string = ''
  @State isCustomImage: boolean = false
  @State selectedTemplateIndex: number = -1  // -1 = 自由组合模式
  @State showTemplateDialog: boolean = false
  @State templateBtnPressed: boolean = false
  @State lineHeightValue: number = 1.8
  @State titleWeightValue: number = 1
  @State contentWeightValue: number = 0
  @State enableTextShadow: boolean = false
  @State paletteR: number = 116
  @State paletteG: number = 36
  @State paletteB: number = 209
  @State showPalette: boolean = false
  @State customFontColor: string = '#7424D1'
  @State useCustomFontColor: boolean = false
  @State showExportDialog: boolean = false
  @State exportChunkCount: number = 0
  @State exportChunks: string[] = []
  @State renderKey: number = 0
  @State paletteAlgorithm: string = 'tailwind'

  private noteId: number = -1
  private db = DatabaseHelper.getInstance()
  private templateRegistry = TemplateRegistry.getInstance()

  // 纯白极简模板：无场景图，用纯渐变模式
  get isSolidMode(): boolean {
    return this.selectedTemplateIndex >= 0 &&
      CARD_TEMPLATES[this.selectedTemplateIndex].sceneImageIndex === -1
  }

  /**
   * 构建当前卡片样式的 JSON 字符串，用于持久化保存
   */
  buildCardStyleJson(): string {
    const style: Record<string, Object> = {
      'templateIndex': this.templateIndex,
      'selectedTemplateIndex': this.selectedTemplateIndex,
      'swatchIndex': this.swatchIndex,
      'layoutIndex': this.layoutIndex,
      'fontSize': this.fontSize,
      'author': this.author,
      'sizeIndex': this.sizeIndex,
      'fontColorIndex': this.fontColorIndex,
      'textAlignValue': this.textAlignValue,
      'gradientDirValue': this.gradientDirValue,
      'customColor1': this.customColor1,
      'customColor2': this.customColor2,
      'useCustomColor': this.useCustomColor,
      'customImageUri': this.customImageUri,
      'isCustomImage': this.isCustomImage,
      'lineHeightValue': this.lineHeightValue,
      'titleWeightValue': this.titleWeightValue,
      'contentWeightValue': this.contentWeightValue,
      'enableTextShadow': this.enableTextShadow,
      'customFontColor': this.customFontColor,
      'useCustomFontColor': this.useCustomFontColor,
      'paletteR': this.paletteR,
      'paletteG': this.paletteG,
      'paletteB': this.paletteB,
      'paletteAlgorithm': this.paletteAlgorithm
    }
    console.info('[CardStudio] buildCardStyleJson: ' + JSON.stringify(style))
    return JSON.stringify(style)
  }

  /**
   * 从 JSON 恢复卡片样式设置
   */
  restoreCardStyle(json: string): void {
    if (!json || json.length === 0) return
    try {
      const s = JSON.parse(json) as Record<string, Object>
      if (s['templateIndex'] !== undefined) this.templateIndex = s['templateIndex'] as number
      if (s['selectedTemplateIndex'] !== undefined) this.selectedTemplateIndex = s['selectedTemplateIndex'] as number
      if (s['swatchIndex'] !== undefined) this.swatchIndex = s['swatchIndex'] as number
      if (s['layoutIndex'] !== undefined) this.layoutIndex = s['layoutIndex'] as number
      if (s['fontSize'] !== undefined) this.fontSize = s['fontSize'] as number
      if (s['author'] !== undefined) this.author = s['author'] as string
      if (s['sizeIndex'] !== undefined) this.sizeIndex = s['sizeIndex'] as number
      if (s['fontColorIndex'] !== undefined) this.fontColorIndex = s['fontColorIndex'] as number
      if (s['textAlignValue'] !== undefined) this.textAlignValue = s['textAlignValue'] as number
      if (s['gradientDirValue'] !== undefined) this.gradientDirValue = s['gradientDirValue'] as number
      if (s['customColor1'] !== undefined) this.customColor1 = s['customColor1'] as string
      if (s['customColor2'] !== undefined) this.customColor2 = s['customColor2'] as string
      if (s['useCustomColor'] !== undefined) this.useCustomColor = s['useCustomColor'] as boolean
      if (s['customImageUri'] !== undefined) this.customImageUri = s['customImageUri'] as string
      if (s['isCustomImage'] !== undefined) this.isCustomImage = s['isCustomImage'] as boolean
      if (s['lineHeightValue'] !== undefined) this.lineHeightValue = s['lineHeightValue'] as number
      if (s['titleWeightValue'] !== undefined) this.titleWeightValue = s['titleWeightValue'] as number
      if (s['contentWeightValue'] !== undefined) this.contentWeightValue = s['contentWeightValue'] as number
      if (s['enableTextShadow'] !== undefined) this.enableTextShadow = s['enableTextShadow'] as boolean
      if (s['customFontColor'] !== undefined) this.customFontColor = s['customFontColor'] as string
      if (s['useCustomFontColor'] !== undefined) this.useCustomFontColor = s['useCustomFontColor'] as boolean
      if (s['paletteR'] !== undefined) this.paletteR = s['paletteR'] as number
      if (s['paletteG'] !== undefined) this.paletteG = s['paletteG'] as number
      if (s['paletteB'] !== undefined) this.paletteB = s['paletteB'] as number
      if (s['paletteAlgorithm'] !== undefined) this.paletteAlgorithm = s['paletteAlgorithm'] as string
      console.info('[CardStudio] restoreCardStyle OK')
    } catch (e) {
      console.warn('[CardStudio] restoreCardStyle parse error:', JSON.stringify(e))
    }
  }

  aboutToAppear(): void {
    const params = router.getParams() as Record<string, Object>
    if (params && params['noteId']) {
      this.noteId = Number(params['noteId'])
      this.loadNote()
    } else {
      this.title = '我的第一篇笔记'
      this.content = '在安静的夜晚，伴着轻柔的音乐写下今天的灵感。'
    }
  }

  async loadNote(): Promise<void> {
    try {
      const note = await this.db.getNote(this.noteId)
      if (note) {
        this.title = note.title
        this.content = note.content.replace(/[#*`>\-\[\]()!_~]/g, '').trim()
        // 恢复卡片样式
        if (note.type === 'card' && note.cardStyle && note.cardStyle.length > 0) {
          this.restoreCardStyle(note.cardStyle)
        }
      }
    } catch (e) {
      console.error('[CardStudio] loadNote error:', JSON.stringify(e))
    }
  }

  build() {
    Stack() {
      // 页面背景：响应当前状态
      // 有模板时用图片；自由模式下用渐变色
      if (this.selectedTemplateIndex < 0) {
        // 渐变模式：默认用主题背景色，用户选择后再用渐变色
        if (this.swatchIndex < 0 && !this.useCustomColor) {
          // 默认状态：主题背景色
          Column().width('100%').height('100%')
            .backgroundColor(this.tokens.bg)
        } else {
          // 用户选择了渐变色
          Column().width('100%').height('100%')
            .linearGradient({
              direction: this.gradientDirValue === GRADIENT_TOP_BOTTOM ? GradientDirection.Bottom : (this.gradientDirValue === GRADIENT_LEFT_RIGHT ? GradientDirection.Right : GradientDirection.RightBottom),
              colors: [
                [this.useCustomColor ? this.customColor1 : SWATCHES[this.swatchIndex].color1, 0.0],
                [this.useCustomColor ? this.customColor2 : SWATCHES[this.swatchIndex].color2, 1.0]
              ]
            })
            .brightness(0.8)
        }
      } else {
        // 图片模式：显示模糊背景图
        Image(this.isCustomImage ? this.customImageUri : TEMPLATES[this.templateIndex].image)
          .width('130%').height('130%')
          .objectFit(ImageFit.Cover)
          .scale({ x: 1.2, y: 1.2 })
          .blur(80).brightness(1.3)
          .position({ x: '-15%', y: '-15%' })
      }

      // 半透明暗化层（渐变模式下更亮，图片模式下正常）
      Column().width('100%').height('100%')
        .backgroundColor(this.selectedTemplateIndex < 0 ? this.tokens.glassLight : this.tokens.glass)
      Scroll() {
        Column() {
          this.buildHeader()
          this.buildTemplateButton()
          this.buildCardPreview()
          this.buildBottomToolbar()
        }.width('100%')
      }.width('100%').height('100%').scrollBar(BarState.Off)

      // 模板预览弹窗（原生磨砂玻璃选择器）
      FrostedTemplateSelector({
        visible: this.showTemplateDialog,
        selectedIndex: this.selectedTemplateIndex >= 0 ? this.selectedTemplateIndex : 0,
        title: this.title,
        body: this.content,
        author: this.author,
        onConfirm: (index: number) => {
          this.applyTemplate(index)
          this.showTemplateDialog = false
        },
        onFreeMode: () => {
          this.selectedTemplateIndex = -1
          this.showTemplateDialog = false
        },
        onClose: () => {
          this.showTemplateDialog = false
        }
      })

      // ═══ 导出确认弹窗 ═══
      if (this.showExportDialog) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor(this.tokens.glass)
          .position({ x: 0, y: 0 })
          .onClick(() => { this.showExportDialog = false })

        Column() {
          Text('导出确认')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.tokens.textPrimary)
            .margin({ bottom: 16 })

          Text('卡片导出文字上限为 400 字，超出部分将生成额外卡片。')
            .fontSize(14)
            .fontColor(this.tokens.textMuted)
            .textAlign(TextAlign.Center)
            .margin({ bottom: 8 })

          Text('本次导出将为您生成 ' + this.exportChunkCount + ' 张卡片')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.tokens.secondary)
            .margin({ bottom: 24 })

          Row({ space: 12 }) {
            Button('取消')
              .width(100).height(40)
              .borderRadius(20)
              .fontSize(14)
              .fontColor(this.tokens.textMuted)
              .backgroundColor(this.tokens.glassLight)
              .onClick(() => { this.showExportDialog = false })

            Button('确认导出')
              .width(100).height(40)
              .borderRadius(20)
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.tokens.bg)
              .linearGradient({
                direction: GradientDirection.Right,
                colors: [['#c4b5fd', 0.0], ['#67e8f9', 1.0]]
              })
              .onClick(() => { this.doExport(this.exportChunks) })
          }
        }
        .width(280)
        .padding(24)
        .borderRadius(20)
        .backgroundColor(this.tokens.surface)
        .backgroundBlurStyle(BlurStyle.BACKGROUND_ULTRA_THICK, { scale: 4.0 })
        .shadow({ radius: 32, color: 'rgba(0, 0, 0, 0.4)', offsetY: 8 })
        .border({ width: 1, color: this.tokens.glass })
        .position({ x: '50%', y: '50%' })
        .translate({ x: '-50%', y: '-50%' })
      }
    }.width('100%').height('100%')
    .expandSafeArea([SafeAreaType.SYSTEM],[SafeAreaEdge.TOP,SafeAreaEdge.BOTTOM])
  }

  @Builder buildHeader() {
    NavBar({ title: '卡片工作室', showBack: true, transparent: true })
  }

  // ── 彩虹渐变「选择模板」按钮（Header 和卡片之间）──
  @Builder buildTemplateButton() {
    Row() {
      Stack() {
        Column().width('100%').height('100%').borderRadius(20)
          .linearGradient({
            angle: 32,
            colors: [['#03a9f4', 0.0], ['#f441a5', 0.33], ['#ffeb3b', 0.66], ['#03a9f4', 1.0]]
          })
        Text('选择模板').fontSize(13).fontWeight(FontWeight.Bold)
          .fontColor(this.templateBtnPressed ? '#ffffff' : '#1a1a2e')
          .padding({ left: 20, right: 20, top: 8, bottom: 8 })
          .borderRadius(20)
          .backgroundColor(this.templateBtnPressed ? 'rgba(0,0,0,0)' : 'rgba(255,255,255,0.5)')
          .animation({ duration: 200 })
      }
      .height(36).borderRadius(20).clip(true)
      .opacity(this.templateBtnPressed ? 1.0 : 0.45)
      .animation({ duration: 200 })
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down) this.templateBtnPressed = true
        else if (event.type === TouchType.Up || event.type === TouchType.Cancel) this.templateBtnPressed = false
      })
      .onClick(() => { this.showTemplateDialog = true })
    }.width('100%').padding({ left: 24, right: 24, top: 8, bottom: 8 })
  }

  @Builder buildCardPreview() {
    Column() {
      ForEach([this.renderKey], (_key: number) => {
        CardRenderer({
          mode: this.isSolidMode ? CARD_MODE_SOLID : CARD_MODE_SCENE,
          sceneImage: this.isSolidMode ? '' : (this.isCustomImage ? this.customImageUri : TEMPLATES[this.templateIndex].image),
          gradientStart: this.useCustomColor ? this.customColor1 : SWATCHES[this.swatchIndex >= 0 ? this.swatchIndex : 0].color1,
          gradientEnd: this.useCustomColor ? this.customColor2 : SWATCHES[this.swatchIndex >= 0 ? this.swatchIndex : 0].color2,
          overlayColor: this.useCustomColor ? this.customColor1 : SWATCHES[this.swatchIndex >= 0 ? this.swatchIndex : 0].color1,
          overlayOpacity: this.selectedTemplateIndex >= 0
            ? CARD_TEMPLATES[this.selectedTemplateIndex].overlayOpacity : 0.3,
          cardRatio: SIZE_OPTIONS[this.sizeIndex].ratio,
          template: this.layoutIndex,
          title: this.title,
          content: this.content,
          author: this.author,
          fontSize: this.fontSize,
          fontColor: this.useCustomFontColor ? this.customFontColor : FONT_COLORS[this.fontColorIndex],
          textAlign: this.textAlignValue,
          gradientDir: this.gradientDirValue,
          frostedMode: this.selectedTemplateIndex >= 0,
          lineHeightMultiplier: this.lineHeightValue,
          titleWeight: this.titleWeightValue,
          contentWeight: this.contentWeightValue,
          enableTextShadow: this.enableTextShadow,
          snapshotId: 'cardRendererInner'
        })
      }, (key: number) => key.toString())
    }
    .width('90%')
    .margin({ top: 8 })
    .id('cardRendererSnapshot')
  }

  @Builder buildBottomToolbar() {
    Column() {
      this.buildTabBar()
      this.buildTabContent()
    }.width('100%').padding({left:16,right:16,top:8,bottom:24})
    .backgroundColor(this.tokens.glassLight)
    .backgroundBlurStyle(BlurStyle.BACKGROUND_THICK, { scale: 3.0 })
    .border({ width: { top: 1 }, color: 'rgba(255, 255, 255, 0.15)' })
    .borderRadius({topLeft:16,topRight:16})
  }

  @Builder buildTabBar() {
    Row({space:0}) {
      ForEach(TAB_LABELS, (label:string, i:number) => {
        Column() {
          Text(label).fontSize(13)
            .fontWeight(this.activeTab===i?FontWeight.Bold:FontWeight.Normal)
            .fontColor(this.activeTab===i?this.tokens.secondary:this.tokens.textMuted)
            .padding({left:16,right:16,top:8,bottom:4})
          if (this.activeTab===i) {
            Row().width(24).height(3).borderRadius(1.5)
              .backgroundColor(this.tokens.secondary).animation({duration:200})
          }
        }.onClick(()=>{this.activeTab=i})
      })
    }.width('100%').justifyContent(FlexAlign.SpaceAround)
  }

  @Builder buildTabContent() {
    Scroll() {
      if (this.activeTab===0) { this.buildTabBackground() }
      else if (this.activeTab===1) { this.buildTabText() }
      else { this.buildTabSize() }
    }.width('100%').height(200).scrollBar(BarState.Off).animation({duration:200})
  }

  @Builder buildTabBackground() {
    Column() {
      this.buildSectionLabel('场景模板')
      Scroll() {
        Row({space:6}) {
          ForEach(TEMPLATES, (t:Template,i:number)=>{this.buildTemplateThumb(t,i)},(t:Template)=>t.name)
                  // 自定义图片按钮
          Column() {
            Text('+').fontSize(20).fontColor(this.tokens.textMuted).fontWeight(FontWeight.Lighter)
            Text('自定义').fontSize(8).fontColor(this.tokens.textMuted).margin({top:2})
          }
          .width(56).height(72).borderRadius(8)
          .backgroundColor(this.tokens.glassLight)
          .border({width:1,color:'rgba(196,181,253,0.2)',style:BorderStyle.Dashed})
          .justifyContent(FlexAlign.Center)
          .onClick(()=>{this.pickCustomImage()})
        }
        .padding({top:6,bottom:4})
      }.width('100%').scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off)

      this.buildSectionLabel('排版模板')
      Row({space:6}) {
        ForEach(LAYOUT_NAMES, (name:string,i:number)=>{
          Text(name).fontSize(11)
            .fontWeight(this.layoutIndex===i?FontWeight.Bold:FontWeight.Normal)
            .fontColor(this.layoutIndex===i?this.tokens.secondary:this.tokens.textMuted)
            .padding({left:10,right:10,top:5,bottom:5}).borderRadius(DT.RADIUS_FULL)
            .backgroundColor(this.layoutIndex===i?this.tokens.glass:'transparent')
            .onClick(()=>{this.layoutIndex=i; this.selectedTemplateIndex=-1})
        })
      }.margin({top:6})

      this.buildSectionLabel('渐变配色')
      Scroll() {
        Row({space:8}) {
          ForEach(SWATCHES, (s:SwatchPair,i:number)=>{this.buildSwatchDot(s,i)})
        }
      }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%').margin({top:6})

      this.buildSectionLabel('渐变方向')
      Row({space:6}) {
        ForEach(GRAD_DIR_LABELS, (label:string,i:number)=>{
          Text(label).fontSize(11)
            .fontWeight(this.gradientDirValue===GRAD_DIR_VALUES[i]?FontWeight.Bold:FontWeight.Normal)
            .fontColor(this.gradientDirValue===GRAD_DIR_VALUES[i]?this.tokens.secondary:this.tokens.textMuted)
            .padding({left:10,right:10,top:5,bottom:5}).borderRadius(DT.RADIUS_FULL)
            .backgroundColor(this.gradientDirValue===GRAD_DIR_VALUES[i]?this.tokens.glass:'transparent')
            .onClick(()=>{this.gradientDirValue=GRAD_DIR_VALUES[i]; this.selectedTemplateIndex=-1})
        })
      }.margin({top:6})

      // 自定义渐变色 — 调色盘
      this.buildSectionLabel('自定义渐变')
      Column() {
        // 预览 + HEX
        Row({space:10}) {
          Column().width(36).height(36).borderRadius(18)
            .backgroundColor(this.customColor1)
            .shadow({radius:4,color:'rgba(0,0,0,0.2)',offsetY:1})
          Text(this.customColor1.toUpperCase())
            .fontSize(14).fontFamily('monospace').fontWeight(FontWeight.Bold)
            .fontColor(this.tokens.textPrimary)
        }.width('100%')

        // RGB 三滑块
        Row({space:8}) {
          Text('R').fontSize(11).fontColor('#f43f5e').fontWeight(FontWeight.Bold).width(16)
          Slider({value:this.paletteR,min:0,max:255,step:1})
            .blockColor('#f43f5e').trackColor(this.tokens.surface)
            .selectedColor('#f43f5e').trackThickness(3).layoutWeight(1)
            .onChange((v:number)=>{this.paletteR=v})
          Text(this.paletteR.toString()).fontSize(11).fontColor(this.tokens.textMuted).width(30).textAlign(TextAlign.Center)
        }.width('100%').margin({top:8})

        Row({space:8}) {
          Text('G').fontSize(11).fontColor('#22c55e').fontWeight(FontWeight.Bold).width(16)
          Slider({value:this.paletteG,min:0,max:255,step:1})
            .blockColor('#22c55e').trackColor(this.tokens.surface)
            .selectedColor('#22c55e').trackThickness(3).layoutWeight(1)
            .onChange((v:number)=>{this.paletteG=v})
          Text(this.paletteG.toString()).fontSize(11).fontColor(this.tokens.textMuted).width(30).textAlign(TextAlign.Center)
        }.width('100%').margin({top:4})

        Row({space:8}) {
          Text('B').fontSize(11).fontColor('#3b82f6').fontWeight(FontWeight.Bold).width(16)
          Slider({value:this.paletteB,min:0,max:255,step:1})
            .blockColor('#3b82f6').trackColor(this.tokens.surface)
            .selectedColor('#3b82f6').trackThickness(3).layoutWeight(1)
            .onChange((v:number)=>{this.paletteB=v})
          Text(this.paletteB.toString()).fontSize(11).fontColor(this.tokens.textMuted).width(30).textAlign(TextAlign.Center)
        }.width('100%').margin({top:4})

        // 色阶预览
        Text(getColorName(this.paletteR,this.paletteG,this.paletteB) + ' 色阶')
          .fontSize(11).fontColor(this.tokens.textMuted).width('100%').margin({top:10,bottom:4})

        Scroll() {
          Row({space:4}) {
            ForEach(this.buildPaletteShades(), (shade:ShadeResult,idx:number) => {
              Column() {
                Text(shade.shade.toString())
                  .fontSize(8).fontColor(shade.isLight?'#6b7280':'#ffffff')
                Text(shade.hex)
                  .fontSize(7).fontFamily('monospace').fontColor(shade.isLight?'#6b7280':'#ffffff')
              }
              .width(32).height(48)
              .backgroundColor(shade.hex)
              .borderRadius(6)
              .justifyContent(FlexAlign.End)
              .alignItems(HorizontalAlign.Center)
              .padding({bottom:4})
              .onClick(()=>{
                this.customColor1 = shade.hex
                const shades = this.buildPaletteShades()
                if (idx > 0) {
                  this.customColor2 = shades[idx - 1].hex
                } else if (idx < shades.length - 1) {
                  this.customColor2 = shades[idx + 1].hex
                } else {
                  this.customColor2 = shade.hex
                }
                this.useCustomColor = true
                this.swatchIndex = -1
                this.selectedTemplateIndex = -1
              })
            })
          }
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
        .margin({top:4})
      }
      .width('100%').padding({top:8,bottom:8,left:12,right:12})
      .borderRadius(DT.RADIUS_MD)
      .backgroundColor(this.tokens.glassLight)
      .margin({top:6})
    }.width('100%')
  }

  @Builder buildTabText() {
    Column() {
      TextInput({text:this.title,placeholder:'卡片标题'}).fontSize(15)
        .fontColor(this.tokens.textPrimary).placeholderColor(this.tokens.textMuted)
        .backgroundColor(this.tokens.glass).borderRadius(DT.RADIUS_SM).padding(12)
        .width('100%').onChange((value:string)=>{this.title=value})

      TextInput({text:this.content,placeholder:'卡片正文内容...'}).fontSize(14)
        .fontColor(this.tokens.textPrimary).placeholderColor(this.tokens.textMuted)
        .backgroundColor(this.tokens.glass).borderRadius(DT.RADIUS_SM).padding(12)
        .width('100%').height(56).margin({top:8})
        .maxLength(10000)
        .onChange((value:string)=>{this.content=value})

      Row() {
        Text(this.content.length + '/10000')
          .fontSize(11)
          .fontColor(this.content.length > 9500 ? DT.ACCENT_DANGER : this.tokens.textMuted)
        Blank()
        if (this.content.length > 350) {
          Text('导出将生成 ' + this.splitText(this.content, 400).length + ' 张卡片')
            .fontSize(11)
            .fontColor(this.tokens.secondary)
        }
      }
      .width('100%')
      .margin({top:4})

      TextInput({text:this.author,placeholder:'署名'}).fontSize(14)
        .fontColor(this.tokens.textPrimary).placeholderColor(this.tokens.textMuted)
        .backgroundColor(this.tokens.glass).borderRadius(DT.RADIUS_SM).padding(12)
        .width('100%').margin({top:8}).onChange((value:string)=>{this.author=value})

      Row({space:8}) {
        Text('A').fontSize(11).fontColor(this.tokens.textMuted)
        Slider({value:this.fontSize,min:12,max:24,step:1})
          .blockColor(this.tokens.secondary).trackColor(this.tokens.surface)
          .selectedColor(this.tokens.secondary).trackThickness(3).layoutWeight(1)
          .onChange((value:number)=>{this.fontSize=value; this.selectedTemplateIndex=-1})
        Text('A').fontSize(15).fontColor(this.tokens.textMuted)
        Text(this.fontSize.toString()).fontSize(11).fontColor(this.tokens.textMuted).width(24).textAlign(TextAlign.Center)
      }.width('100%').margin({top:10})

      Text('字体颜色').fontSize(11).fontColor(this.tokens.textMuted).width('100%').margin({top:10,bottom:4})
      Row({space:6}) {
        ForEach(FONT_COLORS, (color:string,i:number)=>{
          Stack() {
            Column().width(26).height(26).borderRadius(13).backgroundColor(color)
              .border({width:this.fontColorIndex===i?2:0,color:this.tokens.secondary})
            if (this.fontColorIndex===i) {
              Text('✓').fontSize(11).fontColor(this.tokens.bg).fontWeight(FontWeight.Bold)
            }
          }.onClick(()=>{this.fontColorIndex=i; this.useCustomFontColor=false; this.selectedTemplateIndex=-1})
        })
      }.width('100%').margin({top:10})

      Row({space:8}) {
        Text('对齐').fontSize(11).fontColor(this.tokens.textMuted)
        ForEach(ALIGN_LABELS, (label:string,i:number)=>{
          Text(label).fontSize(13)
            .fontColor(this.textAlignValue===i?this.tokens.secondary:this.tokens.textMuted)
            .fontWeight(this.textAlignValue===i?FontWeight.Bold:FontWeight.Normal)
            .padding({left:12,right:12,top:6,bottom:6}).borderRadius(DT.RADIUS_SM)
            .backgroundColor(this.textAlignValue===i?this.tokens.glass:'transparent')
            .onClick(()=>{this.textAlignValue=i; this.selectedTemplateIndex=-1})
        })
      }.width('100%').margin({top:10})

      // ── 行间距 ──
      Row({space:8}) {
        Text('行距').fontSize(11).fontColor(this.tokens.textMuted)
        Slider({value:this.lineHeightValue,min:1.2,max:2.5,step:0.1})
          .blockColor(this.tokens.secondary).trackColor(this.tokens.surface)
          .selectedColor(this.tokens.secondary).trackThickness(3).layoutWeight(1)
          .onChange((value:number)=>{this.lineHeightValue=value; this.selectedTemplateIndex=-1})
        Text(this.lineHeightValue.toFixed(1)).fontSize(11).fontColor(this.tokens.textMuted).width(28).textAlign(TextAlign.Center)
      }.width('100%').margin({top:10})

      // ── 标题字重 ──
      Text('标题字重').fontSize(11).fontColor(this.tokens.textMuted).width('100%').margin({top:10,bottom:4})
      Row({space:6}) {
        ForEach(FONT_WEIGHT_TITLE_LABELS, (label:string,i:number)=>{
          Text(label).fontSize(11)
            .fontWeight(this.titleWeightValue===i?FontWeight.Bold:FontWeight.Normal)
            .fontColor(this.titleWeightValue===i?this.tokens.secondary:this.tokens.textMuted)
            .padding({left:12,right:12,top:5,bottom:5}).borderRadius(DT.RADIUS_FULL)
            .backgroundColor(this.titleWeightValue===i?this.tokens.glass:'transparent')
            .onClick(()=>{this.titleWeightValue=i; this.selectedTemplateIndex=-1})
        })
      }.width('100%')

      // ── 正文字重 ──
      Text('正文字重').fontSize(11).fontColor(this.tokens.textMuted).width('100%').margin({top:10,bottom:4})
      Row({space:6}) {
        ForEach(FONT_WEIGHT_CONTENT_LABELS, (label:string,i:number)=>{
          Text(label).fontSize(11)
            .fontWeight(this.contentWeightValue===i?FontWeight.Bold:FontWeight.Normal)
            .fontColor(this.contentWeightValue===i?this.tokens.secondary:this.tokens.textMuted)
            .padding({left:12,right:12,top:5,bottom:5}).borderRadius(DT.RADIUS_FULL)
            .backgroundColor(this.contentWeightValue===i?this.tokens.glass:'transparent')
            .onClick(()=>{this.contentWeightValue=i; this.selectedTemplateIndex=-1})
        })
      }.width('100%')

      // ── 文字阴影 ──
      Row({space:8}) {
        Text('文字阴影').fontSize(11).fontColor(this.tokens.textMuted)
        Blank()
        Toggle({ type: ToggleType.Switch, isOn: this.enableTextShadow })
          .selectedColor(this.tokens.secondary).switchPointColor('#ffffff')
          .onChange((isOn:boolean)=>{this.enableTextShadow=isOn; this.selectedTemplateIndex=-1})
      }.width('100%').margin({top:10})
    }.width('100%')
  }

  @Builder buildTabSize() {
    Column() {
      ForEach(SIZE_OPTIONS, (opt:SizeOption,i:number)=>{
        Row() {
          Column() {
            Text(opt.label).fontSize(14).fontWeight(FontWeight.Bold).fontColor(this.tokens.textPrimary)
            Text(opt.desc+'  '+opt.w+'x'+opt.h).fontSize(11).fontColor(this.tokens.textMuted)
          }.alignItems(HorizontalAlign.Start)
          Blank()
          if (i===this.sizeIndex) {
            Text('✓').fontSize(14).fontColor(this.tokens.secondary).fontWeight(FontWeight.Bold)
          }
        }.width('100%').padding({left:14,right:14,top:10,bottom:10}).borderRadius(DT.RADIUS_SM)
        .backgroundColor(i===this.sizeIndex?this.tokens.glassLight:this.tokens.glass)
        .margin({top:i===0?0:6})
        .onClick(()=>{this.sizeIndex=i})
      })

      Button() {
        Text('导出卡片').fontSize(14).fontWeight(FontWeight.Bold).fontColor(this.tokens.bg)
      }.width('100%').height(48).borderRadius(24).backgroundColor(this.tokens.secondary)
      .shadow({radius:12,color:'rgba(196,181,253,0.25)',offsetY:2})
      .margin({top:14}).onClick(()=>{this.exportCard()})

      if (this.exportStatus) {
        Text(this.exportStatus).fontSize(12).fontColor(this.tokens.textMuted).margin({top:6})
      }
    }.width('100%')
  }

  @Builder buildSectionLabel(label:string) {
    Text(label).fontSize(11).fontColor(this.tokens.textMuted).width('100%').margin({top:8,bottom:2})
  }

  @Builder buildTemplateThumb(t:Template, i:number) {
    Stack() {
      Image(t.image).width('100%').height('100%').objectFit(ImageFit.Cover)
      Text(t.name).fontSize(9).fontWeight(FontWeight.Medium).fontColor(this.tokens.textPrimary)
        .width('100%').textAlign(TextAlign.Center).padding({top:4,bottom:4})
        .linearGradient({angle:0,
          colors:[['rgba(26,26,46,0.9)',0.0],['transparent',1.0]]})
        .position({x:0,y:'100%'}).translate({x:0,y:-20})
    }.width(56).height(72).borderRadius(8).clip(true)
    .border({width:2,color:this.templateIndex===i?this.tokens.secondary:'transparent'})
    .scale({x:this.templateIndex===i?1.05:1.0,y:this.templateIndex===i?1.05:1.0})
    .animation({duration:200}).onClick(()=>{this.templateIndex=i; this.isCustomImage=false; this.selectedTemplateIndex=-1})
  }


  // ── 应用模板 ──
  // ── 调色盘色阶生成 ──
  buildPaletteShades(): ShadeResult[] {
    return generatePalette(this.paletteR, this.paletteG, this.paletteB, 0, 11, this.paletteAlgorithm)
  }

  applyTemplate(index:number): void {
    const tmpl = CARD_TEMPLATES[index]
    this.selectedTemplateIndex = index
    this.templateIndex = tmpl.sceneImageIndex >= 0 ? tmpl.sceneImageIndex : 0
    this.swatchIndex = tmpl.swatchIndex
    this.layoutIndex = tmpl.layoutIndex
    this.fontSize = tmpl.fontSize
    this.fontColorIndex = tmpl.fontColorIndex
    this.gradientDirValue = tmpl.gradientDir
    this.isCustomImage = false
    this.lineHeightValue = 1.8
    this.titleWeightValue = 1
    this.contentWeightValue = 0
    this.enableTextShadow = false
    this.useCustomFontColor = false
    this.customFontColor = '#7424D1'
    this.paletteR = 116
    this.paletteG = 36
    this.paletteB = 209

    // 记录模板使用（用于最近使用功能）
    this.templateRegistry.recordUsage(tmpl.name)
  }


  @Builder buildSwatchDot(s:SwatchPair, i:number) {
    Stack() {
      Column().width(30).height(30).borderRadius(15)
        .linearGradient({direction: this.gradientDirValue === GRADIENT_TOP_BOTTOM ? GradientDirection.Bottom : (this.gradientDirValue === GRADIENT_LEFT_RIGHT ? GradientDirection.Right : GradientDirection.RightBottom), colors:[[s.color1,0.0],[s.color2,1.0]]})
      if (this.swatchIndex===i && !this.useCustomColor) {
        Text('✓').fontSize(13).fontColor(this.tokens.bg).fontWeight(FontWeight.Bold)
      }
    }.onClick(()=>{this.swatchIndex=i; this.useCustomColor=false; this.selectedTemplateIndex=-1})
  }


  async pickCustomImage(): Promise<void> {
    try {
      const photoPicker = new photoAccessHelper.PhotoViewPicker()
      const result = await photoPicker.select({
        MIMEType: photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE,
        maxSelectNumber: 1
      })
      if (result && result.photoUris && result.photoUris.length > 0) {
        this.customImageUri = result.photoUris[0]
        this.isCustomImage = true
        this.selectedTemplateIndex = -1
      }
    } catch (e) {
      console.error('[CardStudio] pickCustomImage error:', JSON.stringify(e))
    }
  }

  async requestPhotoPermission(): Promise<boolean> {
    try {
      const context = getContext()
      const atManager = abilityAccessCtrl.createAtManager()
      const result = await atManager.requestPermissionsFromUser(
        context,
        ['ohos.permission.WRITE_IMAGEVIDEO', 'ohos.permission.READ_IMAGEVIDEO']
      )
      return result.authResults[0] === 0
    } catch (e) {
      console.error('[CardStudio] permission request error:', JSON.stringify(e))
      return false
    }
  }

  // 计算卡片可视区域能显示的行数
  getLinesPerCard(): number {
    const cardWidth: number = 360 * 0.9  // 常见手机宽度 * 90%
    const ratio: number = SIZE_OPTIONS[this.sizeIndex].ratio
    // aspectRatio = width/height, 所以 height = width/ratio
    const cardHeight: number = cardWidth / ratio
    // 内容区高度 = 卡片高度 - 标题区 - 署名区 - 上下内边距
    const titleArea: number = (this.fontSize + 6) + 12  // 标题字号 + Blank(12)
    const authorArea: number = (this.fontSize - 2) + 16  // 署名字号 + Blank(16)
    const padding: number = 24 * 2  // padding(24) 上下
    const contentHeight: number = cardHeight - titleArea - authorArea - padding
    // 每行高度 = 字号 * 行距倍数
    const lineHeight: number = this.fontSize * this.lineHeightValue
    const lines: number = Math.floor(contentHeight / lineHeight)
    return Math.max(lines, 3)  // 至少 3 行
  }

  // 按行数分段（替代原来的字数分段）
  splitText(text: string, maxLen: number): string[] {
    const linesPerCard: number = this.getLinesPerCard()
    const lines: string[] = text.split('\n')
    const result: string[] = []
    let currentChunk: string[] = []
    let currentLines: number = 0

    for (let i = 0; i < lines.length; i++) {
      const line: string = lines[i]
      // 空行占 1 行
      if (line.length === 0) {
        if (currentLines + 1 > linesPerCard && currentChunk.length > 0) {
          result.push(currentChunk.join('\n'))
          currentChunk = []
          currentLines = 0
        }
        currentChunk.push('')
        currentLines += 1
        continue
      }
      // 估算这行文字需要的视觉行数
      const contentWidth: number = 360 * 0.9 - 48  // 卡片宽度 - 左右 padding(24)
      const charsPerLine: number = Math.floor(contentWidth / this.fontSize)
      const visualLines: number = Math.max(1, Math.ceil(line.length / charsPerLine))

      // 放不下时，先把当前块存起来
      if (currentLines + visualLines > linesPerCard && currentChunk.length > 0) {
        result.push(currentChunk.join('\n'))
        currentChunk = []
        currentLines = 0
      }
      currentChunk.push(line)
      currentLines += visualLines
    }
    if (currentChunk.length > 0) {
      result.push(currentChunk.join('\n'))
    }
    return result.length > 0 ? result : [text]
  }

  async exportCard(): Promise<void> {
    // 先请求权限
    const hasPermission = await this.requestPhotoPermission()
    if (!hasPermission) {
      promptAction.showToast({ message: '需要相册权限才能导出', duration: 2000 })
      return
    }

    // 分段
    const chunks = this.splitText(this.content, 400)
    this.exportChunks = chunks
    this.exportChunkCount = chunks.length

    if (chunks.length === 1) {
      // 单张直接导出
      await this.doExport(chunks)
    } else {
      // 多张弹确认窗
      this.showExportDialog = true
    }
  }

  async doExport(chunks: string[]): Promise<void> {
    const sizeOpt = SIZE_OPTIONS[this.sizeIndex]
    const originalContent = this.content
    this.showExportDialog = false
    this.exportStatus = '正在导出到相册...'
    try {
      for (let i = 0; i < chunks.length; i++) {
        // 步骤1：改 renderKey + content，ForEach 会销毁旧组件、创建新组件
        await new Promise<void>((r) => {
          setTimeout(() => {
            this.content = chunks[i]
            this.renderKey = i + 1
            r()
          }, 0)
        })
        // 步骤2：等新组件渲染完成（模板模式多层毛玻璃需要更久）
        const ratio = SIZE_OPTIONS[this.sizeIndex].ratio
        const isTemplate = this.selectedTemplateIndex >= 0
        let renderWaitMs = 3500
        if (isTemplate) {
          renderWaitMs = ratio <= 0.6 ? 8000 : 5000
        } else {
          renderWaitMs = ratio <= 0.6 ? 4500 : 3500
        }
        await new Promise<void>((r) => { setTimeout(() => { r() }, renderWaitMs) })
        // 步骤3：截图（带 retry，模板模式等更久）
        let exported = false
        const retryWaitMs = isTemplate ? 2500 : 1000
        for (let retry = 0; retry < 3; retry++) {
          try {
            await ExportHelper.exportToGallery('cardRendererInner', 3.0)
            exported = true
            break
          } catch (retryErr) {
            console.warn('[CardStudio] export retry ' + (retry + 1) + '/3, ratio=' + ratio + ', template=' + isTemplate + ':', JSON.stringify(retryErr))
            await new Promise<void>((r) => { setTimeout(() => { r() }, retryWaitMs) })
          }
        }
        if (!exported) {
          throw new Error('截图失败，已重试3次')
        }
        console.info('[CardStudio] exported card ' + (i + 1) + '/' + chunks.length)
      }
      this.content = originalContent
      this.renderKey = 0
      this.exportStatus = ''
      // 保存卡片记录到数据库（含完整样式 + 完整内容）
      try {
        const cardTitle = this.title || '未命名卡片'
        const cardStyleJson = this.buildCardStyleJson()
        await this.db.createNote({
          title: cardTitle,
          content: originalContent,
          tags: '__card__,' + sizeOpt.label,
          type: 'card',
          cardStyle: cardStyleJson
        })
      } catch (saveErr) {
        console.warn('[CardStudio] save card record failed:', JSON.stringify(saveErr))
      }
      promptAction.showToast({
        message: '已保存 ' + chunks.length + ' 张卡片到相册 (' + sizeOpt.label + ')',
        duration: 2000
      })
    } catch (e) {
      this.content = originalContent
      this.renderKey = 0
      console.error('[CardStudio] export error:', JSON.stringify(e))
      this.exportStatus = ''
      promptAction.showToast({
        message: '导出失败: ' + JSON.stringify(e),
        duration: 3000
      })
    }
  }
}
