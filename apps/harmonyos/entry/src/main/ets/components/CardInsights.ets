import { DatabaseHelper } from '../database/DatabaseHelper'
import { DiaryPalette } from '../model/DiaryPalette'
import { dayKey, localDay } from '../model/Diary'
import { shiftDays } from '../model/Insights'
import { cardData, standardCards, CardSnapshot } from '../model/Cards'
import { CardReport, CardMetric, CardHit } from '../model/CardReport'

@Component
export struct CardInsights {
  @StorageProp('diaryPalette') colors: DiaryPalette = new DiaryPalette()
  anchor: string = ''
  onSelect: (day: string) => void = () => {}
  @State filter: string = ''
  @State term: string = ''
  @State start: string = ''
  @State end: string = ''
  @State pageStart: number = 0
  @State busy: boolean = false
  @State message: string = ''
  @State data: CardReport = new CardReport('', '', 0)
  @State version: number = 0
  private scroll: Scroller = new Scroller()
  private active: boolean = false

  aboutToAppear(): void {
    this.active = true
    this.start = shiftDays(this.anchor, -29)
    this.end = this.anchor
    this.search(0)
  }

  aboutToDisappear(): void {
    this.active = false
  }

  pick(start: boolean): void {
    DatePickerDialog.show({ start: new Date(1900, 0, 1), end: new Date(),
      selected: localDay((start ? this.start : this.end) || this.anchor),
      onDateAccept: (date: Date) => {
        if (start) this.start = dayKey(date)
        else this.end = dayKey(date)
      } })
  }

  async search(offset: number): Promise<void> {
    if (this.busy) return
    if (this.start && this.start > this.end) {
      this.message = '起始日期不能晚于结束日期'
      return
    }
    this.busy = true
    this.message = ''
    try {
      const result = new CardReport(this.filter, this.term, offset)
      const rows = await DatabaseHelper.getInstance().getStore().querySql(
        `SELECT day,cards,plan,action,review,improve,journal,positives,negatives,lessons
          FROM diary WHERE removed=0 AND day BETWEEN ? AND ? AND
          (cards<>'' OR plan<>'' OR action<>'' OR review<>'' OR improve<>'' OR journal<>''
            OR positives<>'' OR negatives<>'' OR lessons<>'') ORDER BY day DESC`,
        [this.start || '1900-01-01', this.end])
      try {
        let count = 0
        const legacy = new CardSnapshot(standardCards())
        while (this.active && rows.goToNextRow()) {
          const snapshot = cardData(rows.getString(1)) ?? legacy
          const fields: string[] = []
          for (let index = 0; index < 8; index++) fields.push(rows.getString(index + 2))
          result.collect(rows.getString(0), snapshot, fields)
          if (++count % 80 === 0) await new Promise<void>((resolve: () => void) => { setTimeout(resolve, 1) })
        }
      } finally {
        rows.close()
      }
      if (!this.active) return
      this.data = result
      this.pageStart = offset
      this.version++
      this.scroll.scrollEdge(Edge.Top)
    } catch (_) {
      if (this.active) this.message = '无法读取卡片，请重试'
    } finally {
      if (this.active) this.busy = false
    }
  }

  build() {
    Column({ space: 8 }) {
      Row({ space: 5 }) {
        TextInput({ text: this.filter, placeholder: '模板、组合或卡片名' }).layoutWeight(1)
          .onChange((value: string) => { this.filter = value })
        TextInput({ text: this.term, placeholder: '卡片内容' }).layoutWeight(1)
          .onChange((value: string) => { this.term = value }).onSubmit(() => { this.search(0) })
      }.enabled(!this.busy)
      Row({ space: 4 }) {
        Button(this.start || '最早').padding(0).fontSize(12).layoutWeight(1).fontColor(this.colors.ink)
          .backgroundColor(this.colors.soft).onClick(() => { this.pick(true) })
        Button(this.end).padding(0).fontSize(12).layoutWeight(1).fontColor(this.colors.ink)
          .backgroundColor(this.colors.soft).onClick(() => { this.pick(false) })
        Button('全部').padding(7).fontSize(13).backgroundColor(this.colors.soft).fontColor(this.colors.accent)
          .onClick(() => { this.start = ''; this.end = dayKey(new Date()); this.search(0) })
        Button('查询').padding(7).fontSize(13).backgroundColor(this.colors.accent).fontColor(this.colors.onAccent)
          .onClick(() => { this.search(0) })
      }.width('100%').enabled(!this.busy)
      Text(this.message || (this.busy ? '查询中…' : '共 ' + this.data.matched + ' 项，含已隐藏卡片。仅汇总开启统计的卡片。'))
        .fontSize(13).fontColor(this.colors.muted)
      Scroll(this.scroll) {
        Column({ space: 8 }) {
          ForEach(Array.from(this.data.metrics.values()), (item: CardMetric) => {
            Column({ space: 4 }) {
              Text(item.title + ' · ' + item.count + ' 天').fontColor(this.colors.accent).fontWeight(FontWeight.Bold)
              Text(item.description()).fontSize(14).fontColor(this.colors.ink)
            }.width('100%').padding(12).backgroundColor(this.colors.soft).borderRadius(14)
          }, (item: CardMetric, index: number) => this.version + ':' + index)
          ForEach(this.data.hits, (item: CardHit) => {
            Column({ space: 4 }) {
              Text(item.day + ' · ' + item.title).fontSize(14).fontColor(this.colors.accent)
              Text(item.text).fontSize(15).fontColor(this.colors.ink).maxLines(3)
            }.width('100%').padding(12).alignItems(HorizontalAlign.Start).backgroundColor(this.colors.paper)
              .borderRadius(14).onClick(() => { this.onSelect(item.day) })
          }, (item: CardHit) => this.version + ':' + item.day + ':' + item.id)
          if (this.data.matched > 40) {
            Row({ space: 8 }) {
              Button('上一页').enabled(!this.busy && this.pageStart > 0).onClick(() => { this.search(this.pageStart - 40) })
              Button('下一页').enabled(!this.busy && this.pageStart + 40 < this.data.matched)
                .onClick(() => { this.search(this.pageStart + 40) })
            }
          }
        }.width('100%')
      }.width('100%').layoutWeight(1)
    }.width('100%').height('100%')
  }
}
