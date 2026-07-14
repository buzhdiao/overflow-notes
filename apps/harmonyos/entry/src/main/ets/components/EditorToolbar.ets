/**
 * 溢出笔记 — 编辑器工具栏 EditorToolbar v1.0
 * 从 NoteEditorPage 提取：返回/保存/编辑预览切换
 * 提取: Dex 2026-06-17
 */

import { DesignTokens as DT } from '../common/DesignTokens'
import { ThemeTokens } from '../common/ThemeManager'
import { IconTokens as I } from '../common/IconTokens'
import { router } from '@kit.ArkUI'

@Component
export struct EditorToolbar {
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
  @Prop showPreview: boolean = false
  @Prop isModified: boolean = false
  @Prop contentLength: number = 0
  onBack?: () => void
  onTogglePreview?: (show: boolean) => void

  build() {
    Column() {
      // 顶部工具栏
      Row() {
        Button() {
          Text(I.ARROW_LEFT)
            .fontFamily(I.FONT_FAMILY)
            .fontSize(20)
            .fontColor(this.tokens.textMuted)
        }
        .backgroundColor(Color.Transparent)
        .onClick(() => {
          if (this.onBack) {
            this.onBack()
          }
        })
      }
      .width('100%')
      .padding({ left: DT.SPACE_LG, right: DT.SPACE_LG, top: DT.SPACE_MD })

      // 编辑/预览切换 + 字数统计
      Row() {
        Button() {
          Text('编辑')
            .fontSize(13)
            .fontColor(this.showPreview ? this.tokens.textMuted : this.tokens.secondary)
            .fontWeight(FontWeight.Medium)
        }
        .height(30)
        .backgroundColor(this.showPreview ? Color.Transparent : this.tokens.surface)
        .borderRadius(DT.RADIUS_SM)
        .onClick(() => {
          if (this.onTogglePreview) {
            this.onTogglePreview(false)
          }
        })

        Button() {
          Text('预览')
            .fontSize(13)
            .fontColor(this.showPreview ? this.tokens.secondary : this.tokens.textMuted)
            .fontWeight(FontWeight.Medium)
        }
        .height(30)
        .backgroundColor(this.showPreview ? this.tokens.surface : Color.Transparent)
        .borderRadius(DT.RADIUS_SM)
        .margin({ left: DT.SPACE_SM })
        .onClick(() => {
          if (this.onTogglePreview) {
            this.onTogglePreview(true)
          }
        })

        Blank()

        Text(this.contentLength + ' 字')
          .fontSize(12)
          .fontColor(this.tokens.textMuted)
      }
      .width('100%')
      .padding({ left: DT.SPACE_LG, right: DT.SPACE_LG, top: DT.SPACE_SM })
    }
  }
}
