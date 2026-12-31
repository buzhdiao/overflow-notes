import { image } from '@kit.ImageKit'
import { loadPixels } from '../common/DiaryPixels'

@Component
export struct DiaryImage {
  name: string = ''
  @Prop expanded: boolean = false
  @State private pixels: image.PixelMap | undefined = undefined
  @State private failed: boolean = false
  private active: boolean = false

  private version: number = 0

  aboutToDisappear(): void {
    this.unload()
  }

  private unload(): void {
    this.version++
    this.active = false
    this.pixels?.release()
    this.pixels = undefined
  }

  private async load(): Promise<void> {
    const version = ++this.version
    this.active = true
    this.failed = false
    try {
      const pixels = await loadPixels(this.name, this.expanded, () => version === this.version)
      if (version === this.version) this.pixels = pixels
      else pixels?.release()
    } catch (_) {
      if (version === this.version) this.failed = true
    }
  }

  build() {
    Stack() {
      if (this.pixels) {
        Image(this.pixels).width('100%').height('100%').objectFit(this.expanded ? ImageFit.Contain : ImageFit.Cover)
      } else if (this.failed) {
        Button('重试').fontSize(13).onClick(() => { this.load() })
      } else {
        Text('加载中…').fontSize(12)
      }
    }.width('100%').height(this.expanded ? '100%' : 84).borderRadius(10).clip(true)
      .onVisibleAreaChange([0], (visible: boolean) => {
        if (visible && !this.active) this.load()
        else if (!visible) this.unload()
      })
  }
}
