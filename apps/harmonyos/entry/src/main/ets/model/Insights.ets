import { TaskStats, tasks, PlanItem } from './Tasks'
import { dayKey, localDay, previousDay } from './Diary'

export const PERIODS: string[] = ['week', 'month', 'year']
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
