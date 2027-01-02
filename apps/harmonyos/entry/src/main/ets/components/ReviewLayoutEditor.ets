import { ReviewLayout, ReviewSources, validLayout } from '../model/Insights'
import { DiaryPalette } from '../model/DiaryPalette'
import { DIARY_SECTIONS } from '../model/Diary'

@Component
export struct ReviewLayoutEditor {
  @StorageProp('diaryPalette') colors: DiaryPalette = new DiaryPalette()
  source: ReviewLayout = new ReviewLayout()
  options: ReviewSources = new ReviewSources()
  period: string = ''
  confirm: (value: ReviewLayout) => Promise<boolean> = async () => false
  cancel: () => void = () => {}
  @State draft: ReviewLayout = new ReviewLayout()
  @State error: string = ''
  @State ids: string[] = []

  aboutToAppear(): void {
    this.draft = JSON.parse(JSON.stringify(this.source)) as ReviewLayout
    this.ids = Array.from(this.options.labels.keys())
    for (const id of this.source.sources) {
      if (!this.ids.includes(id)) this.ids.push(id)
    }
  }

  move(index: number, step: number): void {
    const order = this.draft.order.slice()
    if (index + step < 0 || index + step >= order.length) return
    const value = order[index]
    order.splice(index, 1)
    order.splice(index + step, 0, value)
    this.draft.order = order
  }

  toggle(id: string): void {
    const selected = this.draft.sources
    this.draft.sources = selected.includes(id) ? selected.filter((key: string) => key !== id) : selected.concat(id)
  }

  async save(): Promise<void> {
    if (!validLayout(this.draft)) {
      this.error = '请为四个栏目填写名称'
      return
    }
    if (!await this.confirm(this.draft)) this.error = '保存失败，修改已保留，可重试'
  }

  build() {
    Column({ space: 10 }) {
      Row() {
        Button('取消').fontSize(14).fontColor(this.colors.ink).backgroundColor(this.colors.soft).onClick(this.cancel)
        Text(this.period + '复盘模板').fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.colors.ink)
          .textAlign(TextAlign.Center).layoutWeight(1)
        Button('保存').fontSize(14).fontColor(this.colors.onAccent).backgroundColor(this.colors.accent)
          .onClick(() => { this.save() })
      }.width('100%')
      if (this.error) {
        Text(this.error).fontSize(14).fontColor(this.colors.accent)
      }
      Scroll() {
        Column({ space: 10 }) {
          Text('仅更改本机同周期复盘的名称、提示、顺序和摘录。正文及改进继承不变。')
            .fontColor(this.colors.muted).fontSize(13)
          ForEach(this.draft.order, (field: number, index: number) => {
            Column({ space: 6 }) {
              Row({ space: 6 }) {
                Text(DIARY_SECTIONS[field]).fontSize(15).fontColor(this.colors.accent).layoutWeight(1)
                Button('上移').fontSize(13).height(30).enabled(index > 0).fontColor(this.colors.ink)
                  .backgroundColor(this.colors.soft).onClick(() => { this.move(index, -1) })
                Button('下移').fontSize(13).height(30).enabled(index < 3).fontColor(this.colors.ink)
                  .backgroundColor(this.colors.soft).onClick(() => { this.move(index, 1) })
              }.width('100%')
              TextInput({ text: this.draft.titles[field], placeholder: '栏目名称' }).maxLength(60)
                .onChange((value: string) => { this.draft.titles[field] = value })
              TextArea({ text: this.draft.hints[field], placeholder: '写作提示' }).maxLength(300)
                .constraintSize({ minHeight: 60 }).onChange((value: string) => { this.draft.hints[field] = value })
            }.padding(12).backgroundColor(this.colors.paper).borderRadius(14)
          }, (field: number, index: number) => index + ':' + field)
          Text('本期日记摘录').fontWeight(FontWeight.Bold).fontColor(this.colors.ink)
          Text('可选择本期出现的普通日记卡片。摘录只读，点击记录可回到原日记。')
            .fontSize(13).fontColor(this.colors.muted)
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.ids, (id: string) => {
              Button(this.options.labels.get(id) || '其他周期 · ' + id).margin(3).height(34).fontSize(13)
                .backgroundColor(this.draft.sources.includes(id) ? this.colors.accent : this.colors.soft)
                .fontColor(this.draft.sources.includes(id) ? this.colors.onAccent : this.colors.ink)
                .onClick(() => { this.toggle(id) })
            }, (id: string) => id)
          }
          Button('恢复默认模板').fontColor(this.colors.ink).backgroundColor(this.colors.soft)
            .onClick(() => { this.draft = new ReviewLayout(); this.error = '' })
        }.width('100%').alignItems(HorizontalAlign.Start).padding({ bottom: 24 })
      }.width('100%').layoutWeight(1)
    }.width('100%').height('100%')
  }
}
