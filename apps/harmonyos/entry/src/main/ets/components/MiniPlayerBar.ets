/**
 * MiniPlayerBar — 底部迷你播放条
 * 显示当前播放曲目 + 播放/暂停 + 进度条
 * 点击跳转全屏音乐页
 */

import { router } from '@kit.ArkUI'
import { DesignTokens as DT } from '../common/DesignTokens'
import { ThemeTokens } from '../common/ThemeManager'
import { IconTokens as I } from '../common/IconTokens'

interface MiniPlayerTrack {
  label: string
  artist: string
  sceneIcon: string
  isPlaying: boolean
  progress: number  // 0~100
}

@Component
export struct MiniPlayerBar {
  @Prop visible: boolean = false
  @Prop label: string = ''
  @Prop artist: string = ''
  @Prop sceneIcon: string = ''
  @Prop isPlaying: boolean = false
  @Prop progress: number = 0
  onTogglePlay: () => void = () => {}

  build() {
    Column() {
      // 进度细条（顶部）
      Row()
        .width(this.progress + '%')
        .height(2)
        .borderRadius(1)
        .backgroundColor(this.tokens.secondary)
        .animation({ duration: 500 })

      // 主内容
      Row() {
        // 场景图标
        Text(this.sceneIcon)
          .fontFamily(I.FONT_FAMILY)
          .fontSize(20)
          .fontColor(this.tokens.secondary)

        // 曲名 + 艺术家
        Column() {
          Text(this.label)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.tokens.textPrimary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.artist)
            .fontSize(11)
            .fontColor(this.tokens.textMuted)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .margin({ left: 12 })
        .alignItems(HorizontalAlign.Start)

        // 播放/暂停
        Text(this.isPlaying ? I.PAUSE : I.PLAY)
          .fontFamily(I.FONT_FAMILY)
          .fontSize(20)
          .fontColor(this.tokens.textPrimary)
          .onClick(() => { this.onTogglePlay() })
      }
      .width('100%')
      .height(48)
      .padding({ left: 16, right: 16 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .visibility(this.visible ? Visibility.Visible : Visibility.None)
    .backgroundColor(this.tokens.surface)
    .backgroundBlurStyle(BlurStyle.BACKGROUND_ULTRA_THICK, { scale: 4.0 })
    .border({ width: { top: 1 }, color: this.tokens.glass })
    .shadow({ radius: 16, color: 'rgba(0, 0, 0, 0.3)', offsetY: -4 })
    .onClick(() => {
      router.pushUrl({ url: 'pages/MusicPage' })
    })
  }
}
