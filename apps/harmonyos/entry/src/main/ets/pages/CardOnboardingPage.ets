/**
 * 溢出笔记 — 卡片入口页（紫色引导页）
 * 照搬优化版 index.tsx 风格
 * 深紫背景 + 堆叠渐变卡片 + 文字 + 箭头按钮
 */

import { router } from '@kit.ArkUI'
import { DesignTokens as DT } from '../common/DesignTokens'
import { IconTokens as I } from '../common/IconTokens'
import { SafeAreaHelper } from '../common/SafeAreaHelper'

@Entry
@Component
struct CardOnboardingPage {
  @State statusBarHeight: number = 60

  aboutToAppear(): void {
    SafeAreaHelper.getStatusBarHeight(getContext(this)).then((h: number) => {
      this.statusBarHeight = h
    })
  }

  build() {
    Stack() {
      // ═══ 深紫背景 ═══
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#503981')

      // ═══ 内容 ═══
      Column() {
        // 顶部返回按钮
        Row() {
          Text(I.ARROW_LEFT)
            .fontFamily(I.FONT_FAMILY)
            .fontSize(24)
            .fontColor('#ffffff')
            .onClick(() => { router.back() })

          Blank()
        }
        .width('100%')
        .padding({ left: 16, right: 16 })
        .height(48)
        // 堆叠卡片区域
        this.buildStackedCards()

        // 文字
        Column() {
          Text('用卡片记录每一个\n值得保存的瞬间')
            .fontSize(22)
            .fontWeight(FontWeight.Bold)
            .fontColor('#ffffff')
            .textAlign(TextAlign.Center)
            .lineHeight(32)
        }
        .padding({ left: 40, right: 40 })
        .margin({ top: 40 })

        Blank()

        // 箭头按钮
        Stack() {
          Circle()
            .width(64)
            .height(64)
            .fill('#ffffff')
            .shadow({ radius: 16, color: 'rgba(0,0,0,0.25)', offsetY: 8 })

          Text(I.ARROW_LEFT)
            .fontFamily(I.FONT_FAMILY)
            .fontSize(28)
            .fontColor('#503981')
            .rotate({ angle: 180 })
        }
        .onClick(() => {
          router.pushUrl({ url: 'pages/CardStudioPage' })
        })
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.SpaceBetween)
      .padding({ top: this.statusBarHeight + 16, bottom: 40 })
    }
    .width('100%')
    .height('100%')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  // ── 堆叠渐变卡片 ──
  @Builder
  buildStackedCards() {
    Stack() {
      // 卡片 1（最底层，左倾 -15°）
      this.buildGradientCard('#F4BEE5', -15, 80, 40, 0.7)

      // 卡片 2（中间，0°）
      this.buildGradientCard('#C4DEF1', 0, 140, 70, 0.8)

      // 卡片 3（最上层，右倾 15°）
      this.buildGradientCard('#F4BEE5', 15, 200, 100, 0.85)

      // 闪烁装饰
      this.buildSparkle(40, 30)
      this.buildSparkle(60, 250)
      this.buildSparkle(140, 20)
      this.buildSparkle(200, 280)
      this.buildSparkle(100, 180)
    }
    .width('100%')
    .height(380)
  }

  // ── 单张渐变卡片 ──
  @Builder
  buildGradientCard(color: string, rotation: number, top: number, left: number, opacity: number) {
    Column() {
      Text('溢出笔记')
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor('rgba(255,255,255,0.3)')

      Blank()

      Text('✨')
        .fontSize(32)
        .fontColor('rgba(255,255,255,0.2)')
        .textAlign(TextAlign.Center)
        .width('100%')

      Blank()

      Text('v3.0')
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor('rgba(255,255,255,0.25)')
    }
    .width(220)
    .height(300)
    .borderRadius(24)
    .backgroundColor(color)
    .padding(20)
    .justifyContent(FlexAlign.SpaceBetween)
    .shadow({ radius: 20, color: 'rgba(0,0,0,0.3)', offsetY: 10 })
    .position({ x: left, y: top })
    .rotate({ angle: rotation })
    .opacity(opacity)
  }

  // ── 闪烁装饰 ──
  @Builder
  buildSparkle(top: number, left: number) {
    Text('✦')
      .fontSize(16)
      .fontColor('rgba(255,255,255,0.6)')
      .position({ x: left, y: top })
  }
}
