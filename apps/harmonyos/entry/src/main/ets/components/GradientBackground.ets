/**
 * 霓虹渐变流动背景
 * 基于 CSS background-position 动画 → ArkTS offset 裁剪
 * 原理：200% 大渐变 Column + offset 在 4 个关键帧间循环 + clip 裁剪
 */

@Component
export struct GradientBackground {
  @Prop cardWidth: number = 300
  @Prop cardHeight: number = 400
  @Prop cycleDuration: number = 12000
  @BuilderParam content?: () => void

  @State ox: number = 0
  @State oy: number = 0

  private step: number = 0
  private segMs: number = 0

  aboutToAppear(): void {
    this.segMs = this.cycleDuration / 4
  }

  runLoop(): void {
    const w = this.cardWidth
    const h = this.cardHeight
    const frames: number[][] = [
      [0, -h * 0.5],        // 0%
      [-w * 0.5, -h],       // 25%
      [-w, -h * 0.5],       // 50%
      [-w * 0.5, 0]         // 75%
    ]

    this.step = (this.step + 1) % 4
    const kf = frames[this.step]
    const targetX = kf[0]
    const targetY = kf[1]

    animateTo({
      duration: this.segMs,
      curve: Curve.Linear,
      onFinish: () => this.runLoop()
    }, () => {
      this.ox = targetX
      this.oy = targetY
    })
  }

  build() {
    Stack() {
      Column()
        .width(this.cardWidth * 2)
        .height(this.cardHeight * 2)
        .offset({ x: this.ox, y: this.oy })
        .linearGradient({
          angle: 135,
          colors: [
            ['#00eff8', 0.0],
            ['#f800b4', 0.2],
            ['#ebf503', 0.4],
            ['#02f6c1', 0.6],
            ['#00eff8', 0.8],
            ['#9400f8', 1.0]
          ]
        })

      if (this.content) {
        Column() {
          this.content()
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .padding(24)
      }
    }
    .width(this.cardWidth)
    .height(this.cardHeight)
    .borderRadius(16)
    .clip(true)
    .onAppear(() => {
      this.runLoop()
    })
  }
}
