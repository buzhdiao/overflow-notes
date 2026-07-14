/**
 * 溢出笔记 — Markdown 编辑区组件 MarkdownEditor v1.0
 * 从 NoteEditorPage 提取，含 TextArea + 快捷插入栏
 * 提取: Dex 2026-06-17
 */

import { DesignTokens as DT } from '../common/DesignTokens'
import { ThemeTokens } from '../common/ThemeManager'

@Component
export struct MarkdownEditor {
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
  @Link content: string
  onChange?: (value: string) => void

  build() {
    Column() {
      // 快捷插入栏
      Scroll() {
        Row({ space: 6 }) {
          this.buildInsertButton('- [ ] ', '★ 待办')
          this.buildInsertButton('> ', '❝ 引用')
          this.buildInsertButton('```\n\n```', '</> 代码')
          this.buildInsertButton('## ', 'H2')
          this.buildInsertButton('**', 'B')
        }
        .padding({ left: DT.SPACE_SM, right: DT.SPACE_SM })
      }
      .width('90%')
      .scrollBar(BarState.Off)
      .margin({ top: DT.SPACE_SM, bottom: DT.SPACE_SM })

      // 编辑区
      TextArea({ text: this.content, placeholder: '开始写你的 Markdown 笔记...' })
        .fontSize(DT.EDITOR_FONT_SIZE)
        .fontColor(this.tokens.textPrimary)
        .placeholderColor(this.tokens.textMuted)
        .backgroundColor(Color.Transparent)
        .border({ width: 0 })
        .width('100%')
        .padding({ left: DT.SPACE_LG, right: DT.SPACE_LG })
        .onChange((value: string) => {
          if (this.onChange) {
            this.onChange(value)
          }
        })
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  buildInsertButton(markdown: string, label: string) {
    Button() {
      Text(label)
        .fontSize(13)
        .fontColor(this.tokens.textMuted)
        .fontWeight(FontWeight.Medium)
    }
    .height(30)
    .padding({ left: 10, right: 10 })
    .borderRadius(DT.RADIUS_SM)
    .backgroundColor(this.tokens.surface)
    .border({ width: 1, color: this.tokens.glass })
    .onClick(() => {
      this.content += markdown
      if (this.onChange) {
        this.onChange(this.content)
      }
    })
  }
}
