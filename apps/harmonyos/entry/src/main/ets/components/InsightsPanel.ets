import { DiaryPalette } from '../model/DiaryPalette'
import { dayKey, localDay, previousDay, DIARY_SECTIONS } from '../model/Diary'
import { DaySummary, Summary, Review, PERIODS, SCORE_BANDS, historyFor, monthCells, periodStart,
  scoreBand, shiftDays } from '../model/Insights'
import { InsightsStore } from '../database/InsightsStore'
import { InsightsSearch } from './InsightsSearch'

const TABS: string[] = ['calendar', 'stats', 'review', 'search']
const TITLES: string[] = ['日历', '统计', '复盘', '搜索']
const KINDS: string[] = ['周', '月', '年']
const MARKS: string[] = ['#B7484A', '#A5630D', '#247458', '#306FA7']

export class InsightsController {
  back: () => void = () => {}
  flush: () => Promise<boolean> = async () => true
}

@Component
export struct InsightsPanel {
  @StorageProp('diaryPalette') colors: DiaryPalette = new DiaryPalette()
  controller: InsightsController = new InsightsController()
  initialTab: string = 'calendar'
  day: string = dayKey(new Date())
  onSelect: (day: string) => void = () => {}
  onBack: () => void = () => {}
  onNote: (book: string, note: string) => void = () => {}
  @State tab: string = 'calendar'
  @State anchor: string = ''
  @State kind: string = 'week'
  @State periods: Review = new Review('week', dayKey(new Date()))
  @State days: DaySummary[] = []
  @State summary: Summary = new Summary([], '', '', '')
  @State month: Summary = new Summary([], '', '', '')
  @State year: Summary = new Summary([], '', '', '')
  @State loaded: boolean = false
  @State visible: number = 14
  @State span: number = 7
  @State busy: boolean = false
  @State message: string = ''
  @State status: string = ''
  private store: InsightsStore = new InsightsStore()
  private today: string = dayKey(new Date())
  private index: Map<string, DaySummary> = new Map<string, DaySummary>()
  private scroller: Scroller = new Scroller()
  private timer: number = -1
  private revision: number = 0
  private saved: number = 0
  private writing: Promise<boolean> | null = null

  aboutToAppear(): void {
    this.controller.back = () => { this.leave('') }
    this.controller.flush = () => this.flush()
    this.anchor = this.day
    this.tab = this.initialTab
    this.load()
  }

  aboutToDisappear(): void {
    this.flush()
    this.controller.back = () => {}
    this.controller.flush = async () => true
  }

  async load(): Promise<void> {
    this.busy = true
    this.message = ''
    try {
      this.days = await this.store.summaries(this.today)
      this.index.clear()
      for (const row of this.days) this.index.set(row.day, row)
      this.periods = await this.store.review(this.kind, this.anchor)
      this.loaded = true
      this.summarize()
    } catch (_) {
      this.message = '读取失败，点击重试'
    } finally {
      this.busy = false
    }
  }

  end(kind: string): string {
    const end = previousDay(periodStart(kind, this.anchor, 1))
    return end > this.today ? this.today : end
  }

  summarize(): void {
    this.month = new Summary(this.days, periodStart('month', this.anchor), this.end('month'), this.today)
    this.year = new Summary(this.days, periodStart('year', this.anchor), this.end('year'), this.today)
    const review = this.tab === 'review'
    const end = review ? this.end(this.kind) : this.anchor
    const start = review ? this.periods.start : shiftDays(end, 1 - this.span)
    this.summary = new Summary(this.days, start, end, this.today)
  }

  edit(index: number, value: string): void {
    if (this.busy || this.periods.fields[index] === value) return
    this.periods.edit(index, value)
    this.revision++
    this.status = '待保存'
    clearTimeout(this.timer)
    this.timer = setTimeout(() => { this.flush() }, 500)
  }

  private async write(): Promise<boolean> {
    try {
      while (this.saved !== this.revision) {
        const version = this.revision
        await this.store.save(this.periods)
        this.saved = version
      }
      this.status = '已保存'
      return true
    } catch (_) {
      this.status = '未保存，请重试'
      return false
    } finally {
      this.writing = null
    }
  }

  async flush(): Promise<boolean> {
    clearTimeout(this.timer)
    if (this.writing) return this.writing
    if (this.saved === this.revision) return true
    this.writing = this.write()
    return this.writing
  }

  async leave(day: string): Promise<void> {
    if (this.busy) return
    this.busy = true
    const ok = await this.flush()
    this.busy = false
    if (!ok) return
    if (day) this.onSelect(day)
    else this.onBack()
  }

  async go(tab: string, anchor: string, kind: string): Promise<void> {
    if (this.busy) return
    this.busy = true
    try {
      if (!await this.flush()) return
      if (tab === 'review') this.periods = await this.store.review(kind, anchor)
      const wasSearch = this.tab === 'search'
      this.visible = 14
      this.kind = kind
      this.anchor = anchor
      this.tab = tab
      this.status = ''
      this.summarize()
      if (tab !== 'search' && !wasSearch) this.scroller.scrollEdge(Edge.Top)
    } catch (_) {
      this.message = '读取失败，点击重试'
    } finally {
      this.busy = false
    }
  }

  step(amount: number): string {
    if (this.tab === 'stats') {
      const target = shiftDays(this.anchor, this.span * amount)
      return this.anchor < this.today && target > this.today ? this.today : target
    }
    return periodStart(this.tab === 'review' ? this.kind : 'month', this.anchor, amount)
  }

  selectDate(): void {
    DatePickerDialog.show({
      start: new Date(1900, 0, 1), end: new Date(), selected: localDay(this.anchor),
      onDateAccept: (date: Date) => { this.go(this.tab, dayKey(date), this.kind) }
    })
  }

  label(): string {
    if (this.tab === 'calendar') return this.anchor.slice(0, 7)
    if (this.tab === 'stats') return shiftDays(this.anchor, 1 - this.span) + ' 至 ' + this.anchor
    if (this.kind === 'week') return this.periods.start + ' 至 ' + shiftDays(this.periods.start, 6)
    return this.anchor.slice(0, this.kind === 'year' ? 4 : 7)
  }

  @Builder
  navigation() {
    Row() {
      Button('‹').width(36).height(36).padding(0).fontSize(22).fontColor(this.colors.ink)
        .backgroundColor(this.colors.soft).enabled(this.step(-1) >= '1900-01-01')
        .accessibilityText('上一期').onClick(() => { this.go(this.tab, this.step(-1), this.kind) })
      Text(this.label()).fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.colors.ink)
        .textAlign(TextAlign.Center).layoutWeight(1).onClick(() => { this.selectDate() })
      Button('›').width(36).height(36).padding(0).fontSize(22).fontColor(this.colors.ink)
        .backgroundColor(this.colors.soft).enabled(this.step(1) <= this.today)
        .accessibilityText('下一期').onClick(() => { this.go(this.tab, this.step(1), this.kind) })
    }.width('100%')
  }

  @Builder
  metric(title: string, value: string) {
    Column({ space: 4 }) {
      Text(value).fontSize(19).fontWeight(FontWeight.Bold).fontColor(this.colors.accent)
      Text(title).fontSize(12).fontColor(this.colors.muted)
    }.layoutWeight(1)
  }

  @Builder
  overview(data: Summary) {
    Row() {
      this.metric('记录天数', String(data.days))
      this.metric('已评分', String(data.rated))
      this.metric('平均分', data.average)
      this.metric('连续记录', String(data.streak))
    }.width('100%').padding(12).borderRadius(16).backgroundColor(this.colors.paper)
  }

  @Builder
  record(item: DaySummary, showImprovement: boolean) {
    Column({ space: 6 }) {
      Row() {
        Text(item.day + (item.photos ? '  ·  有图' : '')).fontSize(15).fontColor(this.colors.accent).layoutWeight(1)
        Text(item.scored ? item.score + ' 分' : '未评分').fontSize(14).fontColor(this.colors.muted)
      }.width('100%')
      if (item.excerpt) {
        Text(item.excerpt).fontSize(15).fontColor(this.colors.ink).maxLines(2)
      }
      if (showImprovement && item.improve) {
        Text('改进  ' + item.improve).fontSize(14).fontColor(this.colors.muted).maxLines(3)
      }
    }.padding(14).width('100%').alignItems(HorizontalAlign.Start).backgroundColor(this.colors.paper)
      .borderRadius(14).onClick(() => { this.leave(item.day) })
  }

  @Builder
  cell(date: string, item: DaySummary | undefined) {
    Column({ space: 3 }) {
      Text(String(Number(date.slice(-2)))).fontSize(16)
        .fontColor(date === this.today ? this.colors.accent : this.colors.ink)
        .fontWeight(date === this.today ? FontWeight.Bold : FontWeight.Normal)
      if (item && item.scored) {
        Text(String(item.score) + (item.photos ? ' 图' : '')).fontSize(11).fontColor('#FFFFFF')
          .padding({ left: 4, right: 4, top: 2, bottom: 2 }).borderRadius(8)
          .backgroundColor(MARKS[scoreBand(item.score)])
      } else {
        Text(item ? (item.photos ? '有图' : '已记') : ' ').fontSize(11).fontColor(this.colors.muted)
      }
    }.width('14.28%').height(54).justifyContent(FlexAlign.Center)
      .opacity(date.slice(0, 7) === this.anchor.slice(0, 7) && date <= this.today ? 1 : 0.35)
      .backgroundColor(date === this.anchor ? this.colors.soft : Color.Transparent).borderRadius(12)
      .enabled(date <= this.today && date >= '1900-01-01').onClick(() => { this.leave(date) })
  }

  @Builder
  calendar() {
    Column({ space: 8 }) {
      Row() {
        ForEach(['一', '二', '三', '四', '五', '六', '日'], (label: string) => {
          Text(label).fontSize(13).fontColor(this.colors.muted).layoutWeight(1).textAlign(TextAlign.Center)
        }, (label: string) => label)
      }.width('100%')
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(monthCells(this.anchor), (date: string) => {
          this.cell(date, this.index.get(date))
        }, (date: string) => date)
      }
    }.width('100%').padding(8).backgroundColor(this.colors.paper).borderRadius(16)
    this.overview(this.month)
    Text('点日期查看或补写，点月份切换年月。未评分不计入平均分。')
      .fontSize(13).fontColor(this.colors.muted)
    Text('历史上的今天 · ' + this.today.slice(5)).fontColor(this.colors.ink).fontSize(17).fontWeight(FontWeight.Bold)
    if (!historyFor(this.days, this.today).length) {
      Text('往年这一天还没有记录').fontColor(this.colors.muted)
    }
    ForEach(historyFor(this.days, this.today), (item: DaySummary) => {
      this.record(item, false)
    }, (item: DaySummary) => item.day)
  }

  trend(): string[] {
    const dates: string[] = []
    for (let offset = 1 - this.span; offset <= 0; offset++) dates.push(shiftDays(this.anchor, offset))
    return dates
  }

  @Builder
  bar(date: string, item: DaySummary | undefined) {
    Column({ space: 4 }) {
      if (item && item.scored) {
        if (this.span === 7) {
          Text(String(item.score)).fontSize(11).fontColor(this.colors.ink)
        }
        Column().width('80%').height(Math.max(item.score, 3))
          .backgroundColor(MARKS[scoreBand(item.score)]).borderRadius(4)
      } else {
        Column().width('80%').height(1).backgroundColor(this.colors.muted)
      }
    }.layoutWeight(1).height(130).justifyContent(FlexAlign.End)
      .accessibilityText(date + (item && item.scored ? ' ' + item.score + '分' : ' 未评分'))
      .onClick(() => { this.leave(date) })
  }

  @Builder
  stats() {
    Row({ space: 8 }) {
      ForEach([7, 30], (span: number) => {
        Button('近 ' + span + ' 天').fontSize(14).layoutWeight(1)
          .fontColor(this.span === span ? this.colors.onAccent : this.colors.ink)
          .backgroundColor(this.span === span ? this.colors.accent : this.colors.soft)
          .onClick(() => { this.span = span; this.summarize() })
      }, (span: number) => String(span))
    }.width('100%')
    this.overview(this.summary)
    Column({ space: 10 }) {
      Text('每日分数').fontSize(17).fontColor(this.colors.ink).fontWeight(FontWeight.Bold)
      Row() {
        ForEach(this.trend(), (date: string) => {
          this.bar(date, this.index.get(date))
        }, (date: string) => date)
      }.width('100%')
      Row() {
        Text(shiftDays(this.anchor, 1 - this.span).slice(5)).fontSize(13).fontColor(this.colors.muted)
        Blank()
        Text(this.anchor.slice(5)).fontSize(13).fontColor(this.colors.muted)
      }.width('100%')
      Text('点击柱形查看日记。灰线为未评分，不参与统计。').fontSize(13).fontColor(this.colors.muted)
      Row() {
        this.metric('最低分', this.summary.rated ? String(this.summary.low) : '—')
        this.metric('最高分', this.summary.rated ? String(this.summary.high) : '—')
        this.metric(this.anchor.slice(5, 7) + ' 月均分', this.month.average)
        this.metric(this.anchor.slice(0, 4) + ' 均分', this.year.average)
      }.width('100%')
    }.padding(14).width('100%').backgroundColor(this.colors.paper).borderRadius(16)
    Column({ space: 10 }) {
      Text('分数分布').fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.colors.ink)
      ForEach(SCORE_BANDS, (band: string, index: number) => {
        Row({ space: 10 }) {
          Text(band).width(60).fontSize(14).fontColor(this.colors.ink)
          Progress({ value: this.summary.bands[index], total: Math.max(this.summary.rated, 1) })
            .color(MARKS[index]).backgroundColor(this.colors.soft).layoutWeight(1)
          Text(this.summary.bands[index] + ' 天').fontColor(this.colors.muted).fontSize(14)
        }.width('100%')
      }, (band: string) => band)
    }.padding(14).width('100%').backgroundColor(this.colors.paper).borderRadius(16)
  }

  reviewDays(): DaySummary[] {
    const end = this.end(this.kind)
    return this.days.filter((row: DaySummary) => row.day >= this.periods.start && row.day <= end)
      .slice(0, this.visible)
  }

  @Builder
  field(index: number) {
    Column({ space: 6 }) {
      Text(DIARY_SECTIONS[index]).fontColor(this.colors.accent).fontSize(16).fontWeight(FontWeight.Medium)
      if (index === 0 && !this.periods.manual) {
        Text('自动沿用上一期的改进，编辑后以手写计划为准。').fontSize(13).fontColor(this.colors.muted)
      }
      TextArea({ text: this.periods.fields[index], placeholder: '写下本期' + DIARY_SECTIONS[index].slice(4) })
        .fontSize(16).fontColor(this.colors.ink).backgroundColor(this.colors.soft).width('100%')
        .constraintSize({ minHeight: 90 }).onChange((value: string) => { this.edit(index, value) })
    }.alignItems(HorizontalAlign.Start).width('100%').padding(14).backgroundColor(this.colors.paper).borderRadius(16)
  }

  @Builder
  review() {
    Row({ space: 8 }) {
      ForEach(KINDS, (name: string, index: number) => {
        Button(name + '复盘').fontSize(14).layoutWeight(1)
          .fontColor(this.kind === PERIODS[index] ? this.colors.onAccent : this.colors.ink)
          .backgroundColor(this.kind === PERIODS[index] ? this.colors.accent : this.colors.soft)
          .onClick(() => { this.go('review', this.anchor, PERIODS[index]) })
      }, (name: string) => name)
    }.width('100%')
    this.overview(this.summary)
    this.field(0)
    this.field(1)
    this.field(2)
    this.field(3)
    Row() {
      Text(this.status || '编辑后自动保存').fontSize(14).fontColor(this.colors.muted)
      Blank()
      Button('保存复盘').backgroundColor(this.colors.accent).fontColor(this.colors.onAccent)
        .onClick(() => { this.flush() })
    }.width('100%')
    Text('本期日记与改进').fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.colors.ink)
    if (this.summary.days === 0) {
      Text('这一期还没有记录').fontSize(14).fontColor(this.colors.muted)
    }
    ForEach(this.reviewDays(), (row: DaySummary) => {
      this.record(row, true)
    }, (row: DaySummary) => row.day)
    if (this.summary.days > this.visible) {
      Button('显示更多').fontColor(this.colors.ink).backgroundColor(this.colors.soft)
        .onClick(() => { this.visible += 14 })
    }
  }

  build() {
    Column({ space: 12 }) {
      Row() {
        Button('返回').fontSize(15).fontColor(this.colors.ink).backgroundColor(this.colors.soft)
          .onClick(() => { this.leave('') })
        Blank()
        if (this.tab === 'review' && this.status) {
          Text(this.status).fontSize(13).fontColor(this.colors.muted).margin({ right: 8 })
            .onClick(() => { this.flush() })
        }
        if (this.tab !== 'search' && this.loaded) {
          Button('今天').fontSize(15).fontColor(this.colors.accent).backgroundColor(this.colors.paper)
            .onClick(() => { this.go(this.tab, this.today, this.kind) })
        }
      }.width('100%')
      if (this.message) {
        Button(this.message).fontColor(this.colors.ink).backgroundColor(this.colors.soft)
          .onClick(() => { this.load() })
      } else if (this.loaded) {
        Row({ space: 6 }) {
          ForEach(TITLES, (title: string, index: number) => {
            Button(title).fontSize(15).layoutWeight(1).padding(0)
              .fontColor(this.tab === TABS[index] ? this.colors.onAccent : this.colors.ink)
              .backgroundColor(this.tab === TABS[index] ? this.colors.accent : this.colors.paper)
              .onClick(() => { this.go(TABS[index], this.anchor, this.kind) })
          }, (title: string) => title)
        }.width('100%')
        if (this.tab === 'search') {
          InsightsSearch({ onSelect: (day: string) => { this.leave(day) }, onNote: this.onNote }).layoutWeight(1)
        } else {
          Scroll(this.scroller) {
            Column({ space: 12 }) {
              this.navigation()
              if (this.tab === 'calendar') {
                this.calendar()
              } else if (this.tab === 'stats') {
                this.stats()
              } else {
                this.review()
              }
            }.width('100%').padding({ bottom: 24 }).enabled(!this.busy)
          }.width('100%').layoutWeight(1)
        }
      } else {
        LoadingProgress().width(36).height(36).color(this.colors.accent)
      }
    }.width('100%').height('100%').padding(12).backgroundColor(this.colors.bg)
  }
}
