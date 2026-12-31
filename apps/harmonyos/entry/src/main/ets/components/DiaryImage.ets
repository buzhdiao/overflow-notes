import { image } from '@kit.ImageKit'
import { photoBuffer } from '../common/DiaryPhotos'

@Component
export struct DiaryImage {
  name: string = ''
  @Prop expanded: boolean = false
  @State private pixels: image.PixelMap | undefined = undefined
  @State private failed: boolean = false
  private active: boolean = false

  aboutToAppear(): void {
    this.active = true
    this.load()
  }

  aboutToDisappear(): void {
    this.active = false
    this.pixels?.release()
    this.pixels = undefined
  }

  private async load(): Promise<void> {
    try {
      const buffer = await photoBuffer(this.name)
      if (!this.active) return
      const source = image.createImageSource(buffer)
      try {
        const size = (await source.getImageInfo()).size
        const scale = Math.min(1, 1024 / Math.max(size.width, size.height))
        const pixels = await source.createPixelMap({
          desiredSize: { width: Math.max(1, Math.round(size.width * scale)),
            height: Math.max(1, Math.round(size.height * scale)) }
        })
        if (this.active) this.pixels = pixels
        else pixels.release()
      } finally {
        source.release()
      }
    } catch (_) {
      this.failed = true
    }
  }

  build() {
    Stack() {
      if (this.pixels) {
        Image(this.pixels).width('100%').height('100%').objectFit(this.expanded ? ImageFit.Contain : ImageFit.Cover)
      } else {
        Text(this.failed ? '图片不可用' : '加载中…').fontSize(12)
      }
    }.width('100%').height(this.expanded ? 300 : 84).borderRadius(10).clip(true)
  }
}
