/**
 * ExpandableNav - Expandable card navigation (fixed bottom)
 * Collapsed: toggle button at bottom center
 * Expanded: 4 boxes slide up from bottom-left, covering content
 */

import { router } from '@kit.ArkUI'
import { IconTokens as I } from '../common/IconTokens'
import { ThemeTokens } from '../common/ThemeManager'

@Component
export struct ExpandableNav {
  @StorageLink('themeTokens') tokens: ThemeTokens = {
    bg: '#1A1A2E', surface: '#2D2B48',
    glass: 'rgba(196,181,253,0.22)', glassBorder: 'rgba(196,181,253,0.28)',
    glassLight: 'rgba(196,181,253,0.08)', gradientEnd: '#3d3a5c',
    secondary: '#67E8F9', secondaryGlass: 'rgba(103,232,249,0.15)',
    secondaryLight: 'rgba(103,232,249,0.06)',
    textPrimary: '#F0E6FF', textMuted: '#8A82A6',
    textSecondary: '#D0C5E8',
    primary: '#C4B5FD', primaryGlass: 'rgba(196,181,253,0.25)',
    primaryDark: '#6b5fa0', primaryLight: '#a89cc8',
    accentDark: '#8b5f7a',
    secondaryBg: '#4a3f5c'
  }
  @State navExpanded: boolean = false
  @State breathScale: number = 1.0
  onAnimSelect: () => void = () => {}
  private breathTimer: number = -1
  private breathDir: number = 1

  aboutToAppear(): void {
    this.breathTimer = setInterval(() => {
      if (!this.navExpanded) {
        this.breathScale += 0.005 * this.breathDir
        if (this.breathScale >= 1.06) this.breathDir = -1
        if (this.breathScale <= 0.94) this.breathDir = 1
      } else {
        this.breathScale = 1.0
      }
    }, 30)
  }

  aboutToDisappear(): void {
    if (this.breathTimer >= 0) clearInterval(this.breathTimer)
  }

  build() {
    Stack() {
      // 遮罩层（展开时覆盖其他区域，点击收回）
      if (this.navExpanded) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor('rgba(0,0,0,0.3)')
          .onClick(() => {
            this.navExpanded = false
          })
      }

      // 导航容器 — 固定在底部
      Column() {
        Stack({ alignContent: Alignment.BottomStart }) {
          // 背景渐变层
          Column()
            .width('100%')
            .height('100%')
            .linearGradient({
              direction: GradientDirection.RightBottom,
              colors: [
                ['#ff89cc', 0.0],
                ['#9cb8ec', 0.3],
                ['#00ffee', 0.6],
                ['#62c2fe', 1.0]
              ]
            })

          // box1 (70%) — 笔记
          this.buildBox(0.7, 0, '#fdf497', '#ff53d4', '#62c2fe', I.NOTE, '笔记', () => {
            this.navExpanded = false
            router.pushUrl({ url: 'pages/CreationCenterPage' })
          })

          // box2 (50%) — 卡片
          this.buildBox(0.55, 200, '#91e9ff', '#00acee', '', I.CARD, '卡片', () => {
            this.navExpanded = false
            router.pushUrl({ url: 'pages/CardOnboardingPage' })
          })

          // box3 (40%) — 动画选择
          this.buildBox(0.4, 400, '#c4b5fd', '#67e8f9', '', I.HOME, '动画', () => {
            this.navExpanded = false
            this.onAnimSelect()
          }, 'loading_anim_icon.svg')

          // Toggle 按钮
          Row() {
            Text('+')
              .fontSize(24)
              .fontWeight(FontWeight.Bold)
              .fontColor(Color.White)
              .rotate({ angle: this.navExpanded ? 45 : 0 })
              .animation({ duration: 300, curve: Curve.EaseInOut })
          }
          .width(52)
          .height(52)
          .borderRadius(26)
          .justifyContent(FlexAlign.Center)
          .linearGradient({
            direction: GradientDirection.RightBottom,
            colors: [[this.tokens.secondaryGlass, 0.0], [this.tokens.secondaryGlass, 1.0]]
          })
          .border({ width: 2, color: Color.White })
          .shadow({ radius: 16, color: this.tokens.secondaryGlass, offsetY: 0 })
          .shadow({ radius: 4, color: 'rgba(0,0,0,0.15)', offsetY: 2 })
          .scale({
            x: this.navExpanded ? 1.0 : this.breathScale,
            y: this.navExpanded ? 1.0 : this.breathScale
          })
          .position({
            right: this.navExpanded ? 24 : '50%',
            bottom: this.navExpanded ? 24 : '50%'
          })
          .translate({
            x: this.navExpanded ? 0 : '50%',
            y: this.navExpanded ? 0 : '50%'
          })
          .animation({ duration: 600, curve: Curve.EaseInOut })
          .onClick(() => {
            this.navExpanded = !this.navExpanded
          })
        }
        .width('100%')
        .height(this.navExpanded ? 220 : 64)
        .clip(true)
        .borderRadius({ topLeft: this.navExpanded ? 26 : 0, topRight: this.navExpanded ? 26 : 0 })
        .shadow(this.navExpanded ? { radius: 48, color: 'rgba(100,100,111,0.2)', offsetY: -13 } : { radius: 0 })
        .scale({ x: this.navExpanded ? 1.05 : 1.0, y: this.navExpanded ? 1.05 : 1.0 })
        .animation({ duration: 1000, curve: Curve.EaseInOut })
      }
      .width('100%')
      .alignItems(HorizontalAlign.Center)
      .position({ x: 0, y: '100%' })
      .translate({ y: this.navExpanded ? -220 : -64 })
      .animation({ duration: 1000, curve: Curve.EaseInOut })
    }
    .width('100%')
    .height('100%')
    .hitTestBehavior(HitTestMode.Transparent)
  }

  @Builder
  buildBox(
    sizeRatio: number, delay: number,
    colorA: string, colorB: string, colorC: string,
    icon: string, label: string, onClick: () => void,
    svgPath: string = ''
  ) {
    Stack() {
      // 渐变浮层 (::before 等价)
      if (colorA.length > 0) {
        Column()
          .width('100%')
          .height('100%')
          .borderRadius({ topLeft: 10, topRight: 13, bottomRight: 42, bottomLeft: 0 })
          .linearGradient({
            direction: GradientDirection.RightBottom,
            colors: colorC.length > 0
              ? [[colorA, 0.0], [colorA, 0.05], [colorB, 0.6], [colorC, 0.9]]
              : [[colorA, 0.0], [colorB, 1.0]]
          })
          .opacity(this.navExpanded ? 1.0 : 0.0)
          .animation({ duration: 500, delay: delay })
      }

      // 图标 + 文字（右上角）
      Column({ space: 2 }) {
        if (svgPath.length > 0) {
          Image($rawfile(svgPath))
            .width(21)
            .height(21)
            .fillColor(Color.White)
        } else {
          Text(icon)
            .fontFamily(I.FONT_FAMILY)
            .fontSize(21)
            .fontColor(Color.White)
        }

        if (sizeRatio > 0.15) {
          Text(label)
            .fontSize(9)
            .fontWeight(FontWeight.Medium)
            .fontColor(Color.White)
        }
      }
      .alignItems(HorizontalAlign.Center)
      .position({ right: 10, top: 10 })
    }
    .width(Math.round(360 * sizeRatio))
    .height(Math.round(220 * sizeRatio))
    .backgroundColor(this.tokens.glass)
    .border({
      width: { top: 3, right: 2 },
      color: Color.White
    })
    .borderRadius({ topLeft: 10, topRight: 13, bottomRight: 42, bottomLeft: 0 })
    .shadow({
      radius: 48,
      color: 'rgba(100, 100, 111, 0.36)',
      offsetX: -13,
      offsetY: 13
    })
    .offset({
      x: this.navExpanded ? 0 : -360,
      y: this.navExpanded ? 0 : 220
    })
    .animation({ duration: 1000, delay: delay, curve: Curve.EaseInOut })
    .onClick(onClick)
  }
}
