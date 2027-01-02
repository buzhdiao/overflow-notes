import { TaskStats, tasks, PlanItem } from './Tasks'
import { dayKey, localDay, previousDay, DIARY_SECTIONS, StoredCardAttachment } from './Diary'
import { CardMetric } from './CardReport'
import { cardData, cardText } from './Cards'

export const PERIODS: string[] = ['week', 'month', 'quarter', 'year']
export const SCORE_BANDS: string[] = ['0–59', '60–79', '80–89', '90–100']

export function shiftDays(day: string, distance: number): string {
  const date = localDay(day)
  date.setDate(date.getDate() + distance)
  return dayKey(date)
}

// 始终以本地正午和周期首日计算，避免跨夏令时或月末日期溢出。
export function periodStart(kind: string, day: string, offset: number = 0): string {
  const date = localDay(day)
  if (kind === 'week') return shiftDays(day, offset * 7 - (date.getDay() + 6) % 7)
  date.setDate(1)
  if (kind === 'year') date.setFullYear(date.getFullYear() + offset, 0)
  else if (kind === 'quarter') date.setMonth((Math.floor(date.getMonth() / 3) + offset) * 3)
  else date.setMonth(date.getMonth() + offset)
  return dayKey(date)
}

export function monthCells(day: string): string[] {
  const first = periodStart('month', day)
  const next = periodStart('month', day, 1)
  const cells: string[] = []
  for (let date = periodStart('week', first); date < next; date = shiftDays(date, 1)) cells.push(date)
  while (cells.length % 7 !== 0) cells.push(shiftDays(cells[cells.length - 1], 1))
  return cells
}

export class DaySummary {
  day: string
  score: number
  scored: boolean
  words: number = 0
  tasks: TaskStats = new TaskStats()
  priorStreak: number = 0
  photos: boolean
  excerpt: string
  improve: string

  constructor(day: string, score: number, scored: boolean, photos: boolean, excerpt: string, improve: string) {
    this.day = day
    this.score = score
    this.scored = scored
    this.photos = photos
    this.excerpt = excerpt
    this.improve = improve
  }
}

export function historyFor(days: DaySummary[], day: string): DaySummary[] {
  return days.filter((row: DaySummary) => row.day < day && row.day.slice(5) === day.slice(5))
}

export function scoreBand(score: number): number {
  if (score < 60) return 0
  if (score < 80) return 1
  if (score < 90) return 2
  return 3
}

export class Summary {
  words: number = 0
  tasks: TaskStats = new TaskStats()
  days: number = 0
  rated: number = 0
  average: string = '—'
  high: number = 0
  low: number = 100
  bands: number[] = [0, 0, 0, 0]
  streak: number = 0

  // 连续记录截至选定日期，允许今天尚未记录时仍显示截至昨天的天数。
  constructor(rows: DaySummary[], start: string, end: string, today: string) {
    const recorded = new Set<string>()
    let total = 0
    let prior = 0
    let boundary = ''
    for (const row of rows) {
      if (row.day > end) continue
      recorded.add(row.day)
      if (row.priorStreak) {
        prior = row.priorStreak
        boundary = previousDay(row.day)
      }
      if (row.day < start) continue
      this.days++
      this.words += row.words
      this.tasks.add(row.tasks)
      if (!row.scored) continue
      this.rated++
      this.high = Math.max(row.score, this.high)
      this.low = Math.min(row.score, this.low)
      this.bands[scoreBand(row.score)]++
      total += row.score
    }
    if (this.rated) this.average = (total / this.rated).toFixed(1)
    let cursor = end === today && !recorded.has(end) ? previousDay(end) : end
    while (recorded.has(cursor)) {
      this.streak++
      cursor = previousDay(cursor)
    }
    if (cursor === boundary && this.streak) this.streak += prior
  }
}

export class Review {
  kind: string
  start: string
  fields: string[] = ['', '', '', '']
  manual: boolean = false
  previous: string = ''

  constructor(kind: string, day: string) {
    this.kind = kind
    this.start = periodStart(kind, day)
  }

  load(plan: string, manual: boolean, previous: string): void {
    this.previous = previous
    this.manual = manual || plan.length > 0
    this.fields[0] = this.manual ? plan : (previous.trim() ? previous : '')
  }

  copy(): Review {
    const item = new Review(this.kind, this.start)
    item.manual = this.manual
    item.previous = this.previous
    item.fields = this.fields.slice()
    return item
  }

  key(): string {
    return this.kind + ':' + this.start
  }

  followUp(): string {
    if (!this.previous.trim()) return '上期未填写改进'
    const before = tasks(this.previous).filter((item: PlanItem) => item.state === ' ')
    if (!before.length) return this.fields[0].includes(this.previous) ? '已沿用上期改进，请手动检查落实情况' : '请对照上期改进检查落实情况'
    const current = tasks(this.fields[0])
    let done = 0
    let included = 0
    for (const item of before) {
      const match = current.find((row: PlanItem) => row.text === item.text)
      if (!match) continue
      included++
      if (match.done) done++
    }
    return '上期改进 ' + before.length + ' 项，本期同名计划 ' + included + ' 项，已完成 ' + done + ' 项'
  }

  edit(index: number, value: string): void {
    if (value === this.fields[index]) return
    if (index === 0) this.manual = true
    const fields = this.fields.slice()
    fields[index] = value
    this.fields = fields
  }
}

export class SearchFilter {
  tag: string = ''
  mood: string = ''
  favorite: boolean = false
  term: string = ''
  section: number = -1
  start: string = ''
  end: string = ''
  min: string = ''
  max: string = ''
  location: string = ''
  weather: string = ''
  photos: boolean = false

  validate(): string {
    if (this.start && this.end && this.start > this.end) return '开始日期不能晚于结束日期'
    for (const value of [this.min, this.max]) {
      if (value && (!/^\d{1,3}$/.test(value) || Number(value) > 100)) return '分数须为 0 到 100 的整数'
    }
    if (this.min && this.max && Number(this.min) > Number(this.max)) return '最低分不能超过最高分'
    return ''
  }
}

export class SearchResult {
  day: string = ''
  bookId: string = ''
  noteId: string = ''
  title: string = ''
  excerpt: string = ''
}

// 显示顺序和提示仅用于本机。所有正文读写仍然使用固定的 P、D、C、A 下标。
export class ReviewLayout {
  titles: string[] = ['计划', '执行', '检查', '改进']
  hints: string[] = ['本期要达成什么目标？', '实际完成了什么？', '和计划相比，哪些地方值得保留？', '下一期准备怎样调整？']
  order: number[] = [0, 1, 2, 3]
  sources: string[] = ['4', '5', '6', '7', '3']
}

export function validLayout(layout: ReviewLayout): boolean {
  return !!layout && Array.isArray(layout.titles) && layout.titles.length === 4 &&
    layout.titles.every((value: string) => typeof value === 'string' && !!value.trim() && value.length <= 60) &&
    Array.isArray(layout.hints) && layout.hints.length === 4 &&
    layout.hints.every((value: string) => typeof value === 'string' && value.length <= 300) &&
    Array.isArray(layout.order) && layout.order.length === 4 &&
    [0, 1, 2, 3].every((index: number) => layout.order.includes(index)) &&
    Array.isArray(layout.sources) && new Set<string>(layout.sources).size === layout.sources.length &&
    layout.sources.every((id: string) => typeof id === 'string' && /^([3-7]|c-[A-Za-z0-9-]{1,62})$/.test(id))
}

export class ReviewSources {
  labels: Map<string, string> = new Map<string, string>()
  entries: Map<string, Map<string, string>> = new Map<string, Map<string, string>>()
  metrics: Map<string, CardMetric> = new Map<string, CardMetric>()

  constructor() {
    for (const index of [4, 5, 6, 7, 3]) this.labels.set(String(index), DIARY_SECTIONS[index])
  }

  collect(day: string, fields: string[], cards: string): void {
    const excerpts = new Map<string, string>()
    fields.forEach((value: string, index: number) => {
      const id = String(index + 3)
      if (value.trim()) excerpts.set(id, DIARY_SECTIONS[index + 3] + '  ' + value.trim().slice(0, 160))
    })
    this.entries.set(day, excerpts)
    const snapshot = cardData(cards)
    if (!snapshot) return
    for (const item of snapshot.template.items) {
      if (!item.id.startsWith('c-')) continue
      if (!this.labels.has(item.id)) this.labels.set(item.id, item.title)
      const value = cardText(snapshot, item.id).trim()
      const photos = snapshot.attachments?.filter((photo: StoredCardAttachment) => photo.id === item.id).length ?? 0
      if (!value && !photos) continue
      excerpts.set(item.id, item.title + '  ' + value.slice(0, 160) + (value ? item.unit || '' : '') +
        (photos ? '  ' + photos + ' 张图片' : ''))
      if (item.stats && (value || item.kind === 'photo')) {
        const key = JSON.stringify([item.id, item.kind, item.unit || ''])
        const metric = this.metrics.get(key) ?? new CardMetric(item)
        metric.add(value, photos)
        this.metrics.set(key, metric)
      }
    }
  }

  describe(day: string, layout: ReviewLayout): string {
    const values = this.entries.get(day)
    if (!values) return ''
    const result: string[] = []
    for (const id of layout.sources) {
      const line = values.get(id)
      if (line) result.push(line)
    }
    return result.join('\n')
  }
}
