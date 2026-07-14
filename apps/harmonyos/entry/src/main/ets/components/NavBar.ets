/**
 * NavBar.ets — 通用导航栏组件
 * 自动适配状态栏安全区域，统一返回按钮 + 标题 + 右侧操作
 */

import { router } from '@kit.ArkUI'
import { DesignTokens as DT } from '../common/DesignTokens'
import { ThemeTokens } from '../common/ThemeManager'
import { IconTokens as I } from '../common/IconTokens'
import { SafeAreaHelper } from '../common/SafeAreaHelper'

@Component
export struct NavBar {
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
  @Prop title: string = ''
  @Prop showBack: boolean = true
  @Prop transparent: boolean = false
  @Prop lightText: boolean = false
  onBack?: () => void
  @BuilderParam rightBuilder?: () => void

  @State statusBarHeight: number = 48

  aboutToAppear(): void {
    SafeAreaHelper.getStatusBarHeight(getContext(this)).then((h: number) => {
      this.statusBarHeight = h
    })
  }

  build() {
    Column() {
      // 状态栏占位
      Row()
        .width('100%')
        .height(this.statusBarHeight)

      // 导航栏内容
      Row() {
        // 左侧：返回按钮
        if (this.showBack) {
          Button() {
            Text(I.ARROW_LEFT)
              .fontFamily(I.FONT_FAMILY)
              .fontSize(20)
              .fontColor(this.lightText ? '#ffffff' : this.tokens.textMuted)
          }
          .width(40)
          .height(40)
          .backgroundColor(Color.Transparent)
          .onClick(() => {
            if (this.onBack) {
              this.onBack()
            } else {
              router.back()
            }
          })
        } else {
          // 占位，保持标题居中
          Row().width(40).height(40)
        }

        // 中间：标题
        Text(this.title)
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.lightText ? '#ffffff' : this.tokens.textPrimary)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        // 右侧：自定义操作或占位
        if (this.rightBuilder) {
          this.rightBuilder()
        } else {
          Row().width(40).height(40)
        }
      }
      .width('100%')
      .height(56)
      .padding({ left: 16, right: 16 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .backgroundColor(this.transparent ? Color.Transparent : this.tokens.surface)
  }
}
