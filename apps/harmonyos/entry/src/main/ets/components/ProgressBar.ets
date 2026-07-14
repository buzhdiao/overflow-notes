/**
 * 溢出笔记 — 进度条组件
 * 参考: bolt.new 音乐进度条设计
 */

import { DesignTokens as DT } from '../common/DesignTokens'
import { ThemeTokens } from '../common/ThemeManager'

@Component
export struct ProgressBar {
  @Prop progressPercent: number = 0
  @Prop currentTime: string = '0:00'
  @Prop totalTime: string = '3:45'

  build() {
    Column() {
      // 轨道
      Stack() {
        // 背景轨道
        Row()
          .width('100%')
          .height(4)
          .borderRadius(2)
          .backgroundColor('rgba(255,255,255,0.1)')

        // 填充进度（紫色→青色渐变）
        Row()
          .width(this.progressPercent + '%')
          .height(4)
          .borderRadius(2)
          .linearGradient({
            angle: 90,
            colors: [
              [this.tokens.secondary, 0],
              [this.tokens.secondary, 1]
            ]
          })
      }
      .width('100%')
      .height(4)

      // 时间标记
      Row() {
        Text(this.currentTime)
          .fontSize(11)
          .fontColor('rgba(255,255,255,0.5)')

        Blank()

        Text(this.totalTime)
          .fontSize(11)
          .fontColor('rgba(255,255,255,0.5)')
      }
      .width('100%')
      .margin({ top: 8 })
    }
    .width('85%')
  }
}
