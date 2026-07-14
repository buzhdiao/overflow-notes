/**
 * 溢出笔记 — 播放控制组件
 * 参考: bolt.new 音乐进度条设计
 */

import { DesignTokens as DT } from '../common/DesignTokens'
import { ThemeTokens } from '../common/ThemeManager'
import { IconTokens as I } from '../common/IconTokens'

@Component
export struct PlaybackControls {
  @Prop isPlaying: boolean = false
  onRepeat: () => void = () => {}
  onPrev: () => void = () => {}
  onPlayPause: () => void = () => {}
  onNext: () => void = () => {}
  onPlaylist: () => void = () => {}

  build() {
    Row() {
      // 循环
      Text(I.REPEAT)
        .fontFamily(I.FONT_FAMILY)
        .fontSize(20)
        .fontColor('rgba(255,255,255,0.6)')
        .padding(8)
        .onClick(() => { this.onRepeat() })

      Blank()

      // 上一曲
      Text(I.PREV)
        .fontFamily(I.FONT_FAMILY)
        .fontSize(24)
        .fontColor('rgba(255,255,255,0.6)')
        .padding(8)
        .onClick(() => { this.onPrev() })

      Blank()

      // 播放/暂停按钮
      Stack() {
        Circle()
          .width(56)
          .height(56)
          .fill(this.tokens.secondary)
          .shadow({
            radius: 28,
            color: 'rgba(196,181,253,0.45)',
            offsetY: 8
          })

        Text(this.isPlaying ? I.PAUSE : I.PLAY)
          .fontFamily(I.FONT_FAMILY)
          .fontSize(22)
          .fontColor('#1a1a2e')
      }
      .onClick(() => { this.onPlayPause() })

      Blank()

      // 下一曲
      Text(I.NEXT)
        .fontFamily(I.FONT_FAMILY)
        .fontSize(24)
        .fontColor('rgba(255,255,255,0.6)')
        .padding(8)
        .onClick(() => { this.onNext() })

      Blank()

      // 播放列表
      Text(I.PLAYLIST)
        .fontFamily(I.FONT_FAMILY)
        .fontSize(20)
        .fontColor('rgba(255,255,255,0.6)')
        .padding(8)
        .onClick(() => { this.onPlaylist() })
    }
    .width('85%')
  }
}
