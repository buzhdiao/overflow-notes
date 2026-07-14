/**
 * 溢出笔记 — Markdown 预览组件 MarkdownPreview v1.0
 * 从 NoteEditorPage 提取，可独立复用
 * 提取: Dex 2026-06-17
 */

import { DesignTokens as DT } from '../common/DesignTokens'
import { ThemeTokens } from '../common/ThemeManager'
import { parseInline, InlineSegment, MdToken, MdTokenType } from '../common/MarkdownParser'

@Component
export struct MarkdownPreview {
  @StorageLink('themeTokens') tTokens: ThemeTokens = {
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
  @Prop tokens: MdToken[] = []

  build() {
    Scroll() {
      Column() {
        ForEach(this.tokens, (token: MdToken, index: number) => {
          this.buildToken(token)
        }, (token: MdToken, index: number) => index.toString())
      }
      .width('100%')
      .padding({ left: DT.SPACE_LG, right: DT.SPACE_LG, top: DT.SPACE_MD, bottom: DT.SPACE_XL })
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
  }

  @Builder
  buildToken(token: MdToken) {
    if (token.type === MdTokenType.H1) {
      Text(token.text)
        .fontSize(28)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.tTokens.secondary)
        .margin({ bottom: DT.SPACE_SM })
    } else if (token.type === MdTokenType.H2) {
      Text(token.text)
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.tTokens.secondary)
        .margin({ bottom: DT.SPACE_SM })
    } else if (token.type === MdTokenType.H3) {
      Text(token.text)
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.tTokens.textPrimary)
        .margin({ bottom: DT.SPACE_XS })
    } else if (token.type === MdTokenType.QUOTE) {
      Row() {
        Column()
          .width(3)
          .height('100%')
          .backgroundColor(this.tTokens.secondary)
          .borderRadius(2)

        Text(token.text)
          .fontSize(15)
          .fontColor(this.tTokens.textMuted)
          .fontStyle(FontStyle.Italic)
          .margin({ left: DT.SPACE_SM })
      }
      .width('100%')
      .padding({ top: DT.SPACE_SM, bottom: DT.SPACE_SM })
      .margin({ bottom: DT.SPACE_SM })
    } else if (token.type === MdTokenType.CODE_BLOCK) {
      Column() {
        Text(token.text)
          .fontSize(13)
          .fontColor(this.tTokens.secondary)
          .fontFamily('monospace')
          .width('100%')
      }
      .width('100%')
      .padding(DT.SPACE_MD)
      .borderRadius(DT.RADIUS_SM)
      .backgroundColor(this.tTokens.surface)
      .margin({ bottom: DT.SPACE_MD })
    } else if (token.type === MdTokenType.LIST_ITEM) {
      Row() {
        Text('•')
          .fontSize(16)
          .fontColor(this.tTokens.secondary)
          .margin({ right: DT.SPACE_SM })

        this.buildInlineText(token.text)
      }
      .width('100%')
      .margin({ bottom: DT.SPACE_XS })
    } else if (token.type === MdTokenType.HR) {
      Divider()
        .color(this.tTokens.surface)
        .width('100%')
        .margin({ top: DT.SPACE_MD, bottom: DT.SPACE_MD })
    } else {
      this.buildInlineText(token.text)
    }
  }

  @Builder
  buildInlineText(raw: string) {
    Row() {
      ForEach(parseInline(raw), (seg: InlineSegment, index: number): void => {
        Text(seg.text)
          .fontSize(15)
          .fontColor(this.tTokens.textPrimary)
          .fontWeight(seg.bold ? FontWeight.Bold : FontWeight.Normal)
          .fontStyle(seg.italic ? FontStyle.Italic : FontStyle.Normal)
      })
    }
    .width('100%')
    .margin({ bottom: DT.SPACE_XS })
  }
}
