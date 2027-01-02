import { DiaryPalette } from '../model/DiaryPalette'

@Component
export struct DiaryNavigation {
  @StorageProp('diaryPalette') colors: DiaryPalette = new DiaryPalette()
  navigate: (target: string) => void = () => {}

  build() {
    Row({ space: 6 }) {
      Text('日记').textAlign(TextAlign.Center).layoutWeight(1).fontWeight(FontWeight.Bold).fontColor(this.colors.accent)
      this.destination('回顾', 'calendar')
      this.destination('复盘', 'review')
      this.destination('笔记本', 'books')
    }.width('100%')
  }

  @Builder
  destination(label: string, target: string) {
    Button(label).layoutWeight(1).padding(0).fontSize(15).backgroundColor(this.colors.soft).fontColor(this.colors.ink)
      .onClick(() => { this.navigate(target) })
  }
}
