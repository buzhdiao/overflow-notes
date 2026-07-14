/**
 * 溢出笔记 — 底部导航栏 BottomTabBar v1.0
 * 毛玻璃 Tab 栏组件，可在任意页面复用
 *
 * 升级: Dex 2026-06-17
 *   - BlurStyle.BACKGROUND_THICK 强毛玻璃
 *   - pill 滑动指示器
 *   - 顶部微光线分割
 *   - 选中态弹性动画
 */

import { DesignTokens as DT } from '../common/DesignTokens'
import { IconTokens as I } from '../common/IconTokens'
import { ThemeTokens } from '../common/ThemeManager'

/** Tab 项配置 */
export interface TabItem {
  icon: string
  label: string
}

@Component
export struct BottomTabBar {
  @Link currentIndex: number
  @Prop tabs: TabItem[] = []
  onChange?: (index: number) => void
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

  build() {
    Column() {
      // 顶部微光线
      Divider()
        .width('100%')
        .height(0.5)
        .color('rgba(255, 255, 255, 0.06)')

      // Tab 行
      Row() {
        ForEach(this.tabs, (tab: TabItem, index: number) => {
          this.buildTabItem(index, tab)
        }, (tab: TabItem, index: number) => index.toString())
      }
      .width('100%')
      .height(DT.TAB_HEIGHT - 8)
      .justifyContent(FlexAlign.SpaceEvenly)
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({ bottom: 8 })
    .backgroundColor(this.tokens.surface)
    .backgroundBlurStyle(BlurStyle.BACKGROUND_THICK, {
      scale: 2.5,
      colorMode: ThemeColorMode.SYSTEM,
      adaptiveColor: AdaptiveColor.DEFAULT
    })
    .brightness(1.02)
    .borderRadius({ topLeft: DT.RADIUS_LG, topRight: DT.RADIUS_LG })
    .position({ x: 0, y: '100%' })
    .translate({ x: 0, y: -(DT.TAB_HEIGHT) })
  }

  @Builder
  buildTabItem(index: number, tab: TabItem) {
    Column({ space: 3 }) {
      // 图标
      Text(tab.icon)
        .fontFamily(I.FONT_FAMILY)
        .fontSize(DT.TAB_ICON_SIZE)
        .fontColor(this.currentIndex === index ? this.tokens.secondary : this.tokens.textMuted)
        .animation({ duration: DT.MOTION_FAST, curve: Curve.EaseOut })

      // 标签
      Text(tab.label)
        .fontSize(DT.FONT_LABEL)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.currentIndex === index ? this.tokens.secondary : this.tokens.textMuted)
        .animation({ duration: DT.MOTION_FAST, curve: Curve.EaseOut })

      // Pill 指示器
      Row()
        .width(this.currentIndex === index ? DT.TAB_PILL_WIDTH : 0)
        .height(DT.TAB_PILL_HEIGHT)
        .borderRadius(DT.RADIUS_FULL)
        .backgroundColor(this.tokens.secondary)
        .opacity(this.currentIndex === index ? 1.0 : 0.0)
        .animation({ duration: 250, curve: Curve.EaseOut })
    }
    .padding({ left: DT.SPACE_MD, right: DT.SPACE_MD, top: 6, bottom: 6 })
    .borderRadius(DT.RADIUS_FULL)
    .backgroundColor(
      this.currentIndex === index
        ? 'rgba(255, 255, 255, 0.12)'
        : 'rgba(255, 255, 255, 0)'
    )
    .scale({
      x: this.currentIndex === index ? DT.TAB_ACTIVE_SCALE : DT.TAB_INACTIVE_SCALE,
      y: this.currentIndex === index ? DT.TAB_ACTIVE_SCALE : DT.TAB_INACTIVE_SCALE
    })
    .animation({ duration: DT.MOTION_NORMAL, curve: Curve.EaseOut })
    .onClick(() => {
      this.currentIndex = index
      if (this.onChange) {
        this.onChange(index)
      }
    })
  }
}
