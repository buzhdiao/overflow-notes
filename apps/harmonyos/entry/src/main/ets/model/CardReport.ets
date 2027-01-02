import { CardItem, CardSnapshot, cardText, numericCard } from './Cards'
import { StoredCardAttachment } from './Diary'
import { diaryWords, tasks, PlanItem } from './Tasks'

export class CardMetric {
  title: string
  kind: string
  unit: string
  count: number = 0
  sum: number = 0
  minimum: number = Infinity
  maximum: number = -Infinity
  done: number = 0
  total: number = 0
  moods: Map<string, number> = new Map<string, number>()

  constructor(item: CardItem) {
    this.title = item.title
    this.kind = item.kind
    this.unit = item.unit || ''
  }

  add(text: string, photos: number): void {
    if (this.kind === 'photo') {
      this.count++
      this.sum += photos
      return
    }
    if (!text.trim()) return
    this.count++
    if (numericCard(this.kind)) {
      const value = Number(text)
      this.sum += value
      this.minimum = Math.min(this.minimum, value)
      this.maximum = Math.max(this.maximum, value)
    } else if (this.kind === 'habit') {
      this.total++
      if (text === '1') this.done++
    } else if (this.kind === 'check') {
      const rows = tasks(text)
      this.total += rows.length
      this.done += rows.filter((row: PlanItem) => row.done).length
    } else if (this.kind === 'mood') {
      const mood = text.trim().slice(0, 30)
      this.moods.set(mood, (this.moods.get(mood) || 0) + 1)
    } else this.sum += diaryWords([text])
  }

  description(): string {
    if (this.kind === 'photo') return this.sum + ' 张图片'
    if (numericCard(this.kind)) {
      return '平均 ' + (this.sum / this.count).toFixed(2) + this.unit + '  ·  最低 ' +
        this.minimum + '  ·  最高 ' + this.maximum
    }
    if (this.kind === 'habit' || this.kind === 'check') {
      return '完成 ' + this.done + ' / ' + this.total + (this.total ? '  ·  ' + Math.round(this.done * 100 / this.total) + '%' : '')
    }
    if (this.kind === 'mood') {
      return Array.from(this.moods.keys()).sort((a: string, b: string) =>
        (this.moods.get(b) || 0) - (this.moods.get(a) || 0)).slice(0, 5)
        .map((key: string) => key + ' ' + this.moods.get(key) + ' 次').join('  ·  ')
    }
    return this.sum + ' 字'
  }
}

export class CardHit {
  day: string
  title: string
  text: string
  id: string

  constructor(day: string, title: string, text: string, id: string) {
    this.day = day
    this.title = title
    this.text = text.slice(0, 150)
    this.id = id
  }
}

export class CardReport {
  matched: number = 0
  hits: CardHit[] = []
  metrics: Map<string, CardMetric> = new Map<string, CardMetric>()
  private term: string
  private filter: string
  private offset: number

  constructor(filter: string, term: string, offset: number) {
    this.term = term.trim().toLowerCase()
    this.filter = filter.trim().toLowerCase()
    this.offset = offset
  }

  collect(day: string, snapshot: CardSnapshot, fields: string[]): void {
    for (const item of snapshot.template.items) {
      const title = snapshot.template.name + ' / ' + (item.group ? item.group + ' / ' : '') + item.title
      if (this.filter && !title.toLowerCase().includes(this.filter)) continue
      const text = item.id.startsWith('c-') ? cardText(snapshot, item.id) : fields[Number(item.id)]
      const photos = snapshot.attachments?.filter((entry: StoredCardAttachment) => entry.id === item.id).length ?? 0
      if ((!text.trim() && !photos) || (this.term && !text.toLowerCase().includes(this.term))) continue
      if (this.matched++ >= this.offset && this.hits.length < 40) {
        this.hits.push(new CardHit(day, title + (item.hidden ? ' · 已隐藏' : ''), (photos ? photos + ' 张图片  ' : '') + text, item.id))
      }
      if (!item.stats) continue
      const key = JSON.stringify([item.id, item.kind, item.unit || ''])
      const metric = this.metrics.get(key) ?? new CardMetric(item)
      if (!text.trim() && item.kind !== 'photo') continue
      metric.add(text, photos)
      this.metrics.set(key, metric)
    }
  }
}
