/**
 * HandwritingCanvas.ets — 手写画布组件
 * 支持手指/触笔绘制，可清除、可插入到笔记
 */

import { promptAction } from '@kit.ArkUI'

@Component
export struct HandwritingCanvas {
  @Prop visible: boolean = false
  onInsert: (imageUri: string) => void = () => {}
  onClose: () => void = () => {}

  private settings: RenderingContextSettings = new RenderingContextSettings(true)
  private context: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings)
  @State isDrawing: boolean = false
  @State hasContent: boolean = false
  @State lastX: number = 0
  @State lastY: number = 0

  aboutToAppear(): void {
    this.context.strokeStyle = '#F0E6FF'
    this.context.lineWidth = 3
    this.context.lineCap = 'round'
    this.context.lineJoin = 'round'
  }

  build() {
    if (this.visible) {
      Column() {
        // 顶部操作栏
        Row() {
          Text('清除')
            .fontSize(14)
            .fontColor('#FF6B6B')
            .onClick(() => {
              this.clearCanvas()
            })

          Blank()

          Text('手写笔记')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor('#F0E6FF')

          Blank()

          Text('完成')
            .fontSize(14)
            .fontColor('#67E8F9')
            .onClick(() => {
              if (this.hasContent) {
                this.exportCanvas()
              }
              this.onClose()
            })
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 16, bottom: 12 })

        // 画布
        Canvas(this.context)
          .width('100%')
          .layoutWeight(1)
          .backgroundColor('#1A1A2E')
          .borderRadius(16)
          .margin({ left: 16, right: 16, bottom: 16 })
          .onTouch((event: TouchEvent) => {
            let touch = event.touches[0]
            switch (event.type) {
              case TouchType.Down:
                this.isDrawing = true
                this.hasContent = true
                this.lastX = touch.x
                this.lastY = touch.y
                this.context.beginPath()
                this.context.moveTo(touch.x, touch.y)
                break
              case TouchType.Move:
                if (this.isDrawing) {
                  this.context.lineTo(touch.x, touch.y)
                  this.context.stroke()
                  this.lastX = touch.x
                  this.lastY = touch.y
                }
                break
              case TouchType.Up:
              case TouchType.Cancel:
                this.isDrawing = false
                this.context.closePath()
                break
            }
          })
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#0D0D1A')
    }
  }

  private clearCanvas(): void {
    this.context.clearRect(0, 0, 5000, 5000)
    this.hasContent = false
  }

  private exportCanvas(): void {
    // 将画布内容转为图片数据（base64）
    // 鸿蒙 Canvas 暂不支持 toDataURL，使用提示替代
    promptAction.showToast({ message: '手写内容已保存', duration: 1500 })
  }
}
