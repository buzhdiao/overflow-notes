/**
 * MusicPage — 已禁用（2026-06-28）
 * 原始代码见 MusicPage.ets.disabled
 * 音乐功能暂时不可用
 */

@Entry
@Component
struct MusicPage {
  @StorageLink('themeTokens') tokens: ThemeTokens = { bg: '#1A1A2E', surface: '#2D2B48', glass: 'rgba(196,181,253,0.22)', glassBorder: 'rgba(196,181,253,0.28)', glassLight: 'rgba(196,181,253,0.08)', gradientEnd: '#3d3a5c', secondary: '#67E8F9', secondaryGlass: '#b8d4e8', secondaryLight: 'rgba(103,232,249,0.06)', textPrimary: '#F0E6FF', textMuted: '#8A82A6', primary: '#C4B5FD', primaryGlass: 'rgba(196,181,253,0.25)', primaryDark: '#6b5fa0', primaryLight: '#a89cc8',
    textSecondary: '#D0C5E8',
    accentDark: '#8b5f7a',
    secondaryBg: '#4a3f5c' }
  build() {
    Column() {
      Text('音乐功能暂时不可用')
        .fontSize(16)
        .fontColor(this.tokens.textMuted)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }
}
