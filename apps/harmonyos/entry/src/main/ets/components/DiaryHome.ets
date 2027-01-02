import { DiaryPalette } from '../model/DiaryPalette'

@Component
export struct DiaryHome {
  @StorageProp('diaryPalette') colors: DiaryPalette = new DiaryPalette()
  choose: (target: string) => void = () => {}

  @Builder
  tile(index: string, label: string, target: string) {
    Button({ type: ButtonType.Normal }) {
      Column({ space: 28 }) {
        Text(index).fontSize(18).fontWeight(FontWeight.Medium).fontColor(this.colors.accent)
        Text(label).fontSize(21).fontWeight(FontWeight.Bold).fontColor(this.colors.ink)
      }.width('100%').alignItems(HorizontalAlign.Start).padding(20)
    }.layoutWeight(1).height(136).borderRadius(22).backgroundColor(this.colors.soft)
      .onClick(() => { this.choose(target) })
  }

  build() {
    Scroll() {
      Column({ space: 16 }) {
        Text('PDCA 日记').fontSize(32).fontWeight(FontWeight.Bold).fontColor(this.colors.ink)
        Text('选择栏目后输入应用密码').fontSize(15).fontColor(this.colors.muted)
        Row({ space: 14 }) {
          this.tile('01', '日记', 'diary')
          this.tile('02', '回顾', 'calendar')
        }.width('100%')
        Row({ space: 14 }) {
          this.tile('03', '复盘', 'review')
          this.tile('04', '笔记本', 'books')
        }.width('100%')
      }.alignItems(HorizontalAlign.Start).padding(20).width('100%')
    }.width('100%').height('100%').backgroundColor(this.colors.bg)
  }
}
