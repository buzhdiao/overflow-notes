import { DiaryPalette } from '../model/DiaryPalette'
import { MAX_SCORE } from '../model/Diary'

@Component
export struct DailyScore {
  @StorageProp('diaryPalette') colors: DiaryPalette = new DiaryPalette()
  @Prop score: number
  @Prop scored: boolean
  paper: string = '#FFFFFF'
  onPrivate: () => void = () => {}
  changeScore: (value: number) => void = () => {}
  clearScore: () => void = () => {}

  build() {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        Text('每日分数').fontWeight(FontWeight.Medium).fontColor(this.colors.ink).fontSize(15).height(40)
          .gesture(TapGesture({ count: 3 }).onAction(() => { this.onPrivate() }))
        Button('−').width(34).height(34).padding(0).fontSize(20).backgroundColor(this.colors.soft).fontColor(this.colors.accent)
          .accessibilityText('减一分').enabled(this.score > 0)
          .onClick(() => { this.changeScore(this.score - 1) })
        Slider({ value: this.score, min: 0, max: MAX_SCORE, step: 1 })
          .layoutWeight(1).selectedColor(this.colors.accent).trackColor(this.colors.soft)
          .accessibilityText('每日分数').onChange((value: number) => { this.changeScore(value) })
        Button('＋').width(34).height(34).padding(0).fontSize(18).backgroundColor(this.colors.soft).fontColor(this.colors.accent)
          .accessibilityText('加一分').enabled(this.score < MAX_SCORE)
          .onClick(() => { this.changeScore(this.score + 1) })
        Text(this.score + ' 分').width(49).textAlign(TextAlign.End)
          .fontSize(16).fontWeight(FontWeight.Bold).fontColor(this.colors.accent).height(40)
          .gesture(TapGesture({ count: 3 }).onAction(() => { this.onPrivate() }))
      }.width('100%').padding(12).backgroundColor(this.colors.dark ? this.colors.paper : this.paper).borderRadius(18)
      Text(this.scored ? '已评分 · 撤销评分' : '尚未评分 · 记 0 分').fontSize(13).fontColor(this.colors.accent)
        .onClick(() => {
          if (this.scored) this.clearScore()
          else this.changeScore(0)
        })
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
