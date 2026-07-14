/**
 * ProfileCard.ets — "我的"弹出卡片 v14
 * 全内联，不用 Builder，确保 hover 渐变生效
 */

import { DesignTokens as DT } from '../common/DesignTokens'
import { ThemeTokens } from '../common/ThemeManager'

@Component
export struct ProfileCard {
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
  onClose: () => void = () => {}
  onDataTap: () => void = () => {}
  onAboutTap: () => void = () => {}
  onMessageTap: () => void = () => {}
  onAuthorTap: () => void = () => {}

  @State expanded: boolean = false
  @State hover0: boolean = false  // 数据
  @State hover1: boolean = false  // 关于
  @State hover2: boolean = false  // 作者寄语
  @State hover3: boolean = false  // 关于作者

  build() {
    if (this.visible) {
      Stack({ alignContent: Alignment.Center }) {

        // ═══ 遮罩 ═══
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor('rgba(0, 0, 0, 0.45)')
          .onClick(() => {
            this.expanded = false
            this.onClose()
          })

        // ═══ 卡片 Stack ═══
        Stack({ alignContent: Alignment.BottomStart }) {

          // ── 渐变背景 ──
          Column()
            .width('100%')
            .height('100%')
            .linearGradient({
              direction: GradientDirection.RightBottom,
              colors: [
                ['#fdf497', 0.0],
                ['#ff89cc', 0.3],
                [this.tokens.secondary, 0.6],
                ['#62c2fe', 1.0]
              ]
            })

          // ── 选项 1：数据（70%，最小，最前面）──
          Stack({ alignContent: Alignment.Center }) {
            Column()
              .width('100%')
              .height('100%')
              .borderRadius({ topLeft: 10, topRight: 13, bottomRight: 42, bottomLeft: 0 })
              .linearGradient({
                direction: GradientDirection.RightBottom,
                colors: [['#fdf497', 0.0], ['#fdf497', 0.05], ['#ff53d4', 0.6], ['#62c2fe', 0.9]]
              })
            Column({ space: 2 }) {
              Image($r('app.media.ic_data'))
                .width(21)
                .height(21)
                .fillColor('#ffffff')
              Text('数据')
                .fontSize(9)
                .fontWeight(FontWeight.Medium)
                .fontColor(Color.White)
            }
            .alignItems(HorizontalAlign.Center)
            .position({ right: 10, top: 10 })
          }
          .width(209)
          .height(209)
          .border({ width: { top: 3, right: 2 }, color: Color.White })
          .borderRadius({ topLeft: 10, topRight: 13, bottomRight: 42, bottomLeft: 0 })
          .shadow({ radius: 48, color: 'rgba(100, 100, 111, 0.36)', offsetX: -13, offsetY: 13 })
          .offset({ x: this.expanded ? 0 : -360, y: this.expanded ? 0 : 260 })
          .onHover((h: boolean) => { this.hover0 = h })
          .onClick(() => { this.expanded = false; this.onDataTap() })
          .animation({ duration: 1000, delay: 0, curve: Curve.EaseInOut })

          // ── 选项 2：关于（53.5%，中间）──
          Stack({ alignContent: Alignment.Center }) {
            Column()
              .width('100%')
              .height('100%')
              .borderRadius({ topLeft: 10, topRight: 13, bottomRight: 42, bottomLeft: 0 })
              .linearGradient({
                direction: GradientDirection.RightBottom,
                colors: [['#91e9ff', 0.0], ['#00acee', 1.0]]
              })
            Column({ space: 2 }) {
              Image($r('app.media.ic_about'))
                .width(21)
                .height(21)
                .fillColor('#ffffff')
              Text('关于')
                .fontSize(9)
                .fontWeight(FontWeight.Medium)
                .fontColor(Color.White)
            }
            .alignItems(HorizontalAlign.Center)
            .position({ right: 10, top: 10 })
          }
          .width(159)
          .height(159)
          .border({ width: { top: 3, right: 2 }, color: Color.White })
          .borderRadius({ topLeft: 10, topRight: 13, bottomRight: 42, bottomLeft: 0 })
          .shadow({ radius: 48, color: 'rgba(100, 100, 111, 0.36)', offsetX: -13, offsetY: 13 })
          .offset({ x: this.expanded ? 0 : -360, y: this.expanded ? 0 : 260 })
          .onHover((h: boolean) => { this.hover1 = h })
          .onClick(() => { this.expanded = false; this.onAboutTap() })
          .animation({ duration: 1000, delay: 200, curve: Curve.EaseInOut })

          // ── 选项 3：作者寄语（40%，最大，最后面）──
          Stack({ alignContent: Alignment.Center }) {
            Column()
              .width('100%')
              .height('100%')
              .borderRadius({ topLeft: 10, topRight: 13, bottomRight: 42, bottomLeft: 0 })
              .linearGradient({
                direction: GradientDirection.RightBottom,
                colors: [['#969fff', 0.0], ['#b349ff', 1.0]]
              })
            Column({ space: 2 }) {
              Image($r('app.media.ic_message'))
                .width(21)
                .height(21)
                .fillColor('#ffffff')
              Text('作者寄语')
                .fontSize(9)
                .fontWeight(FontWeight.Medium)
                .fontColor(Color.White)
            }
            .alignItems(HorizontalAlign.Center)
            .position({ right: 10, top: 10 })
          }
          .width(119)
          .height(119)
          .border({ width: { top: 3, right: 2 }, color: Color.White })
          .borderRadius({ topLeft: 10, topRight: 13, bottomRight: 42, bottomLeft: 0 })
          .shadow({ radius: 48, color: 'rgba(100, 100, 111, 0.36)', offsetX: -13, offsetY: 13 })
          .offset({ x: this.expanded ? 0 : -360, y: this.expanded ? 0 : 260 })
          .onHover((h: boolean) => { this.hover2 = h })
          .onClick(() => { this.expanded = false; this.onMessageTap() })
          .animation({ duration: 1000, delay: 400, curve: Curve.EaseInOut })

          // ── 选项 4：关于作者（26.6%，最小，最前面）──
          Stack({ alignContent: Alignment.Center }) {
            Column()
              .width('100%')
              .height('100%')
              .borderRadius({ topLeft: 10, topRight: 13, bottomRight: 42, bottomLeft: 0 })
              .linearGradient({
                direction: GradientDirection.RightBottom,
                colors: [['#f0abfc', 0.0], ['#c084fc', 1.0]]
              })
            Column({ space: 2 }) {
              Image($rawfile('ic_author.svg'))
                .width(21)
                .height(21)
              Text('关于作者')
                .fontSize(9)
                .fontWeight(FontWeight.Medium)
                .fontColor(Color.White)
            }
            .alignItems(HorizontalAlign.Center)
            .position({ right: 10, top: 10 })
          }
          .width(79)
          .height(79)
          .border({ width: { top: 3, right: 2 }, color: Color.White })
          .borderRadius({ topLeft: 10, topRight: 13, bottomRight: 42, bottomLeft: 0 })
          .shadow({ radius: 48, color: 'rgba(100, 100, 111, 0.36)', offsetX: -13, offsetY: 13 })
          .offset({ x: this.expanded ? 0 : -360, y: this.expanded ? 0 : 260 })
          .onHover((h: boolean) => { this.hover3 = h })
          .onClick(() => { this.expanded = false; this.onAuthorTap() })
          .animation({ duration: 1000, delay: 600, curve: Curve.EaseInOut })

          // ── 文字 "Overflow AI" ──
          Text('Overflow AI')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor('#1a1a2e')
            .letterSpacing(1)
            .position({
              x: this.expanded ? '70%' : '50%',
              y: this.expanded ? '80%' : '50%'
            })
            .translate({
              x: this.expanded ? 0 : '-50%',
              y: this.expanded ? 0 : '-50%'
            })
            .animation({ duration: 800, curve: Curve.EaseOut })

        }
        .width(297)
        .height(297)
        .clip(true)
        .borderRadius(26)
        .shadow(this.expanded ? { radius: 48, color: 'rgba(100,100,111,0.2)', offsetY: -13 } : { radius: 0 })
        .scale({ x: this.expanded ? 1.05 : 1.0, y: this.expanded ? 1.05 : 1.0 })
        .animation({ duration: 1000, curve: Curve.EaseInOut })
        .onClick(() => {
          this.expanded = !this.expanded
        })
        .onHover((isHover: boolean) => {
          if (!isHover) {
            this.expanded = false
          }
        })

      }
      .width('100%')
      .height('100%')
      .hitTestBehavior(HitTestMode.Transparent)
    }
  }
}
