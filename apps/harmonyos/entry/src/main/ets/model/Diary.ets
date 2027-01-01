// 栏目顺序同时用于图片归属和备份，新增栏目只在末尾追加。
export const DIARY_SECTIONS: string[] = ['P · 计划', 'D · 执行', 'C · 检查', 'A · 改进', '随笔', '好的地方', '坏的地方', '经验']
export const DIARY_ORDER: number[] = [4, 5, 6, 7, 0, 1, 2, 3]
export const JOURNAL_INDEX = 4
export const MAX_SCORE = 100

export function validScore(value: number): boolean {
  return Number.isInteger(value) && value >= 0 && value <= MAX_SCORE
}

export function dayKey(date: Date): string {
  return date.getFullYear() + '-' + String(date.getMonth() + 1).padStart(2, '0') + '-' +
    String(date.getDate()).padStart(2, '0')
}

export function localDay(key: string): Date {
  return new Date(Number(key.slice(0, 4)), Number(key.slice(5, 7)) - 1, Number(key.slice(8)), 12)
}

export function previousDay(key: string): string {
  const date = localDay(key)
  date.setDate(date.getDate() - 1)
  return dayKey(date)
}

export interface IncomingTask {
  source: string
  raw: string
}

export class Diary {
  inherited?: string
  incoming?: IncomingTask[]
  day: string
  fields: string[] = ['', '', '', '', '', '', '', '']
  mood: string = ''
  tags: string[] = []
  favorite: boolean = false
  removed: boolean = false
  scored: boolean = false
  score: number = 0
  planSnapshot: string = ''
  manualPlan: boolean = false
  photos: string[] = []
  weather: string = ''

  constructor(day: string) {
    this.day = day
  }

  loadPlan(saved: string, manual: boolean, previousAction: string): void {
    // 旧日记没有手动标记，已填写的计划仍需保留。
    this.manualPlan = manual || saved.length > 0
    this.fields[0] = this.manualPlan ? saved : (previousAction.trim() ? previousAction : '')
  }

  hasContent(): boolean {
    return this.favorite || this.mood.length > 0 || this.tags.length > 0 || this.scored || this.score !== 0 || this.photos.length > 0 || this.fields.some((value: string) => value.trim().length > 0)
  }
}

export function nextOne(now: Date): Date {
  const target = new Date(now.getFullYear(), now.getMonth(), now.getDate(), 1)
  if (target.getTime() <= now.getTime()) target.setDate(target.getDate() + 1)
  return target
}

export class DailyWeather {
  day: string
  captured: number
  offsetMinutes: number
  observed: number = 0
  temperature: number | null = null
  status: string = 'pending'
  latitude: number
  longitude: number
  place: string = ''
  summary: string = ''
  source: string = ''

  constructor(time: Date, latitude: number, longitude: number) {
    this.day = dayKey(time)
    this.captured = time.getTime()
    this.offsetMinutes = -time.getTimezoneOffset()
    this.latitude = Math.round(latitude * 100) / 100
    this.longitude = Math.round(longitude * 100) / 100
  }

  localClock(stamp: number = this.captured): string {
    const local = new Date(stamp + this.offsetMinutes * 60000)
    return String(local.getUTCHours()).padStart(2, '0') + ':' + String(local.getUTCMinutes()).padStart(2, '0')
  }

  zone(): string {
    const offset = Math.abs(this.offsetMinutes)
    return 'UTC' + (this.offsetMinutes < 0 ? '-' : '+') + String(Math.floor(offset / 60)).padStart(2, '0') +
      ':' + String(offset % 60).padStart(2, '0')
  }

  description(): string {
    if (this.temperature === null || /°C|℃/.test(this.summary)) return this.summary
    return this.summary + ' ' + Math.round(this.temperature * 10) / 10 + '℃'
  }

  location(): string {
    if (this.source === '手动') return this.place
    return this.place || this.latitude.toFixed(2) + '°, ' + this.longitude.toFixed(2) + '°'
  }
}
