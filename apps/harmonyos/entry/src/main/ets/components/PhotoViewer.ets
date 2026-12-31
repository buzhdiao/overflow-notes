import { DiaryImage } from './DiaryImage'

@Component
export struct PhotoViewer {
  readOnly: boolean = false
  names: string[] = []
  @State current: number = 0
  @State zoom: number = 1
  @State x: number = 0
  @State y: number = 0
  private start: number = 1
  private startX: number = 0
  private startY: number = 0
  onClose: () => void = () => {}
  onRemove: (name: string) => void = () => {}

  move(step: number): void {
    this.current = Math.max(0, Math.min(this.current + step, this.names.length - 1))
    this.zoom = 1
    this.x = 0
    this.y = 0
  }

  build() {
    Column({ space: 8 }) {
      Row() {
        Button('关闭').onClick(this.onClose)
        Blank()
        Text((this.current + 1) + ' / ' + this.names.length).fontColor(Color.White)
        Blank()
        Button('移除').visibility(this.readOnly ? Visibility.Hidden : Visibility.Visible).backgroundColor('#95302C').onClick(() => {
          AlertDialog.show({
            title: '从这篇日记移除图片？',
            message: '移除后可在日记历史版本中查看之前的图片。',
            primaryButton: { value: '取消', action: () => {} },
            secondaryButton: { value: '移除', action: () => { this.onRemove(this.names[this.current]) } }
          })
        })
      }.width('100%')
      Stack() {
        ForEach([this.names[this.current]], (name: string) => {
          DiaryImage({ name: name, expanded: true })
            .scale({ x: this.zoom, y: this.zoom }).translate({ x: this.x, y: this.y })
        }, (name: string) => name)
      }.width('100%').layoutWeight(1).clip(true)
        .gesture(GestureGroup(GestureMode.Exclusive,
          PinchGesture().onActionStart(() => { this.start = this.zoom })
            .onActionUpdate((event: GestureEvent) => {
              this.zoom = Math.min(5, Math.max(1, this.start * event.scale))
              if (this.zoom === 1) this.move(0)
            }),
          PanGesture().onActionStart(() => { this.startX = this.x; this.startY = this.y })
            .onActionUpdate((event: GestureEvent) => {
              if (this.zoom > 1) {
                this.x = this.startX + event.offsetX
                this.y = this.startY + event.offsetY
              }
            }).onActionEnd((event: GestureEvent) => {
              if (this.zoom === 1 && Math.abs(event.offsetX) > 50) this.move(event.offsetX < 0 ? 1 : -1)
            })
        ))
      Row({ space: 8 }) {
        Button('上一张').enabled(this.current > 0).onClick(() => { this.move(-1) })
        Button('复位').onClick(() => { this.move(0) })
        Button('下一张').enabled(this.current + 1 < this.names.length).onClick(() => { this.move(1) })
      }
    }.width('100%').height('100%').padding(10).backgroundColor(Color.Black)
  }
}
