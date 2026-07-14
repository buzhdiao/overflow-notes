/**
 * NoteCardItem - 笔记卡片组件 v3.0
 * 菜单移至页面级（与预设卡片一致），组件只负责渲染卡片 + 选中边框
 * 长按通过回调通知父组件显示菜单
 */

import { router } from '@kit.ArkUI'
import { DesignTokens as DT } from '../common/DesignTokens'
import { ThemeTokens } from '../common/ThemeManager'

interface BorderColors {
  a: string;
  b: string;
  c: string;
}

const BORDER_SCHEMES: BorderColors[] = [
  { a: '#d4b5ff', b: '#7ae8f9', c: '#ff72b6' },
  { a: '#fbbf24', b: '#ff7316', c: '#ff4444' },
  { a: '#44e3a9', b: '#7ae8f9', c: '#b78bfa' },
  { a: '#ff42b6', b: '#d4b5fd', c: '#7ae8f9' },
]

const CARD_W: number = 240
const CARD_H: number = 160
const BORDER_W: number = 246
const BORDER_H: number = 166
const BORDER_RADIUS: number = 18
const BORDER_RADIUS_OUTER: number = 20

@Component
export struct NoteCardItem {
  @Prop noteId: number = 0
  @Prop title: string = ''
  @Prop summary: string = ''
  @Prop tags: string = ''
  @Prop createdAt: number = 0
  @Prop index: number = 0
  @Prop isSearchResult: boolean = false
  @Prop isSelected: boolean = false
  @Prop type: string = 'note'
  @State isHovered: boolean = false
  onLongPress: (noteId: number, title: string) => void = () => {}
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

  formatDate(): string {
    const date = new Date(this.createdAt)
    const now = new Date()
    const diff = now.getTime() - date.getTime()
    const minutes = Math.floor(diff / 60000)
    if (minutes < 1) return '刚才'
    if (minutes < 60) return minutes + '分钟前'
    const hours = Math.floor(minutes / 60)
    if (hours < 24) return hours + '小时前'
    const days = Math.floor(hours / 24)
    if (days < 7) return days + '天前'
    const m = String(date.getMonth() + 1).padStart(2, '0')
    const d = String(date.getDate()).padStart(2, '0')
    return m + '/' + d
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      // ── 彩色边框层1 ──
      Column()
        .width(BORDER_W)
        .height(BORDER_H)
        .borderRadius(BORDER_RADIUS_OUTER)
        .linearGradient({
          direction: GradientDirection.RightBottom,
          colors: [[BORDER_SCHEMES[this.index % 4].c, 0.0], [BORDER_SCHEMES[this.index % 4].a, 1.0]]
        })
        .opacity((this.isSearchResult || this.isSelected || this.isHovered) ? 1 : 0.5)
        .animation({ duration: 150, curve: Curve.EaseOut })

      // ── 彩色边框层2 ──
      Column()
        .width(BORDER_W)
        .height(BORDER_H)
        .borderRadius(BORDER_RADIUS_OUTER)
        .linearGradient({
          direction: GradientDirection.RightTop,
          colors: [[BORDER_SCHEMES[this.index % 4].a, 0.0], [BORDER_SCHEMES[this.index % 4].b, 1.0]]
        })
        .opacity((this.isSearchResult || this.isSelected || this.isHovered) ? 1 : 0.5)
        .animation({ duration: 150, curve: Curve.EaseOut })

      // ── hover 光晕 ──
      if (this.isHovered && !this.isSelected) {
        Column()
          .width(BORDER_W)
          .height(BORDER_H)
          .borderRadius(BORDER_RADIUS_OUTER)
          .shadow({ radius: 16, color: BORDER_SCHEMES[this.index % 4].a, offsetY: 0 })
          .shadow({ radius: 32, color: 'rgba(0,0,0,0.15)', offsetY: 4 })
      }

      // ── 选中光晕 ──
      if (this.isSelected) {
        Column()
          .width(BORDER_W)
          .height(BORDER_H)
          .borderRadius(BORDER_RADIUS_OUTER)
          .shadow({ radius: 24, color: BORDER_SCHEMES[this.index % 4].a, offsetY: 0 })
          .shadow({ radius: 48, color: this.tokens.glass, offsetY: 4 })
      }

      // ── 卡片内容 ──
      Column() {
        Text(this.title || '无标题')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.tokens.textPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Blank().height(8)

        Text(this.summary || '暂无内容')
          .fontSize(13)
          .fontColor(this.tokens.textMuted)
          .maxLines(3)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Blank()

        Row() {
          Text(this.formatDate())
            .fontSize(DT.FONT_LABEL)
            .fontColor(this.tokens.textMuted)

          Blank()

          if (this.tags && this.tags.length > 0) {
            Text(this.tags.split(',')[0].trim())
              .fontSize(DT.FONT_CAPTION)
              .fontColor(this.tokens.secondary)
              .padding({ left: 8, right: 8, top: 2, bottom: 2 })
              .borderRadius(DT.RADIUS_XS)
              .backgroundColor(this.tokens.secondaryGlass)
          }
        }
        .width('100%')
      }
      .width(CARD_W)
      .height(CARD_H)
      .padding(DT.SPACE_MD)
      .borderRadius(BORDER_RADIUS)
      .backgroundColor(this.tokens.secondaryGlass)
      .scale({ x: this.isHovered ? 1.02 : 1, y: this.isHovered ? 1.02 : 1 })
      .animation({ duration: 200, curve: Curve.EaseOut })
      .clip(true)
      .onHover((h: boolean) => {
        this.isHovered = h
      })
      .onClick(() => {
        if (this.type === 'card') {
          router.pushUrl({ url: 'pages/CardStudioPage', params: { noteId: this.noteId } })
        } else {
          router.pushUrl({ url: 'pages/NoteEditorPage', params: { noteId: this.noteId } })
        }
      })
      .gesture(
        LongPressGesture({ repeat: false })
          .onAction(() => {
            this.onLongPress(this.noteId, this.title)
          })
      )
    }
    .width(BORDER_W)
    .height(BORDER_H)
  }
}
