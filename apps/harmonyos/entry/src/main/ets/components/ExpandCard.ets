/**
 * ExpandCard.ets — 交互式气泡扩展卡片
 *
 * 点击 → 两个圆形从对角膨胀覆盖卡片 → 显示隐藏文字
 * 再点 → 收回原态
 *
 * 融合方案：Kimi 的 animateTo + borderRadius 过渡 + 我的点击切换 + CardData 接口
 */

// ── 接口定义 ──

interface CardData {
  bgColor: string
  circleColor: string
  title: string
  revealText: string
}

// ── 组件 ──

@Component
export struct ExpandCard {
  @Prop cardData: CardData = {
    bgColor: '#a78bfa',
    circleColor: this.tokens.secondary,
    title: 'hover me',
    revealText: 'Nice to meet u,\nUiverse'
  }

  @State isExpanded: boolean = false

  private animDuration: number = 500

  private toggleExpand(): void {
    animateTo({ duration: this.animDuration, curve: Curve.EaseInOut }, () => {
      this.isExpanded = !this.isExpanded
    })
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      // ── 主卡片背景 ──
      Column()
        .width(240)
        .height(320)
        .borderRadius(24)
        .backgroundColor(this.cardData.bgColor)

      // ── 左上角圆形（膨胀覆盖） ──
      Column()
        .width(this.isExpanded ? 336 : 128)
        .height(this.isExpanded ? 448 : 176)
        .borderRadius(999)
        .backgroundColor(this.cardData.circleColor)
        .position({
          x: this.isExpanded ? -48 : -64,
          y: this.isExpanded ? -64 : -128
        })

      // ── 右下角圆形（移入 + 变方形） ──
      Stack({ alignContent: Alignment.Center }) {
        Column()
          .width(this.isExpanded ? 240 : 144)
          .height(this.isExpanded ? 320 : 176)
          .borderRadius(this.isExpanded ? 0 : 999)
          .backgroundColor(this.cardData.circleColor)

        // 展开后文字
        Text(this.cardData.revealText)
          .fontSize(20)
          .fontColor('#ffffff')
          .fontWeight(FontWeight.Bold)
          .textAlign(TextAlign.Center)
          .lineHeight(28)
          .opacity(this.isExpanded ? 1 : 0)
          .animation({ duration: this.animDuration, curve: Curve.EaseInOut })
      }
      .position({
        x: this.isExpanded ? 0 : 240 - 144 + 64,
        y: this.isExpanded ? 0 : 320 - 176 + 128
      })

      // ── 初始标题文字 ──
      Text(this.cardData.title)
        .fontSize(24)
        .fontColor('#ffffff')
        .fontWeight(FontWeight.Bold)
        .textAlign(TextAlign.Center)
        .textCase(TextCase.UpperCase)
        .opacity(this.isExpanded ? 0 : 1)
        .animation({ duration: this.animDuration, curve: Curve.EaseInOut })
    }
    .width(240)
    .height(320)
    .borderRadius(24)
    .clip(true)
    .backgroundColor(this.cardData.bgColor)
    .onClick(() => {
      this.toggleExpand()
    })
  }
}
