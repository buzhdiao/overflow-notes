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

// 只校验双端存储格式，不依赖编辑器或本机模板库。旧日记用空串表示没有快照。
export interface StoredCardItem {
  id: string
  title: string
  kind: string
  hint?: string
  icon?: string
  group?: string
  unit?: string
  seed?: string
  color?: string
  height?: string
  days?: string
  carry?: string
  hidden?: boolean
  collapsed?: boolean
  stats?: boolean
}

export interface StoredCardTemplate {
  id: string
  name: string
  version: number
  items: StoredCardItem[]
}

export interface StoredCardValue {
  id: string
  text: string
}

export interface StoredCardAttachment {
  index: number
  id: string
}

export interface StoredCards {
  attachments?: StoredCardAttachment[]
  v: number
  template: StoredCardTemplate
  values: StoredCardValue[]
}

interface StoredCardDate {
  day: string
  id: string
}

interface StoredCardLibrary {
  v: number
  templates: StoredCardTemplate[]
  defaultId: string
  weekday: string
  weekend: string
  monthEnd: string
  dates: StoredCardDate[]
}

const STORED_KINDS: string[] = ['text', 'check', 'number', 'rating', 'habit', 'time', 'progress', 'question',
  'mood', 'table', 'link', 'photo']
const ITEM_KEYS: string[] = ['id', 'title', 'kind', 'hint', 'icon', 'group', 'unit', 'seed', 'color', 'height',
  'carry', 'days', 'hidden', 'collapsed', 'stats']

function cardKeys(value: Object, keys: string[]): boolean {
  return value !== null && typeof value === 'object' && !Array.isArray(value) &&
    Object.keys(value).every((key: string) => keys.includes(key))
}

function cardName(value: string): boolean {
  return typeof value === 'string' && value.length <= 60 && !!value.trim()
}

function validStoredItem(item: StoredCardItem): boolean {
  if (!cardKeys(item, ITEM_KEYS) || !cardName(item.title) || typeof item.id !== 'string') return false
  if (/^[0-7]$/.test(item.id)) {
    if (item.kind !== 'text') return false
  } else if (!/^c-[a-zA-Z0-9-]{1,62}$/.test(item.id) || !STORED_KINDS.includes(item.kind)) return false
  for (const field of [item.hint, item.icon, item.group, item.unit, item.seed]) {
    if (field !== undefined && typeof field !== 'string') return false
  }
  for (const flag of [item.hidden, item.collapsed, item.stats]) {
    if (flag !== undefined && typeof flag !== 'boolean') return false
  }
  if (item.days !== undefined && (typeof item.days !== 'string' || !/^1?2?3?4?5?6?7?$/.test(item.days))) return false
  return (item.color === undefined || ['default', 'blue', 'green', 'orange', 'purple'].includes(item.color)) &&
    (item.height === undefined || ['normal', 'compact', 'tall'].includes(item.height)) &&
    (item.carry === undefined || ['', 'copy', 'unfinished', 'reference'].includes(item.carry))
}

function validStoredTemplate(template: StoredCardTemplate): boolean {
  if (!cardKeys(template, ['id', 'name', 'version', 'items']) || typeof template.id !== 'string' ||
    !/^[a-zA-Z0-9-]{1,64}$/.test(template.id) || !cardName(template.name) ||
    !Number.isSafeInteger(template.version) || template.version < 1 || template.version > 2147483647 ||
    !Array.isArray(template.items) || template.items.length > 64) return false
  const ids = new Set<string>()
  for (const item of template.items) {
    if (!validStoredItem(item) || ids.has(item.id)) return false
    ids.add(item.id)
  }
  return true
}

function validStoredValue(kind: string, text: string): boolean {
  if (typeof text !== 'string') return false
  if (!text) return true
  if (kind === 'habit') return text === '0' || text === '1'
  if (kind !== 'number' && kind !== 'progress' && kind !== 'rating') return true
  if (!/^-?\d+(\.\d+)?$/.test(text)) return false
  const n = Number(text)
  return Number.isFinite(n) && (kind === 'number' || (n >= 0 && n <= 100))
}

export function validCards(value: string, photos?: string[]): boolean {
  if (value === '') return true
  if (typeof value !== 'string' || value.length > 256 * 1024) return false
  try {
    const data = JSON.parse(value) as StoredCards
    if (!cardKeys(data, ['v', 'template', 'values', 'attachments']) || data.v !== 1 || !validStoredTemplate(data.template) ||
      !Array.isArray(data.values) || data.values.length > data.template.items.length) return false
    const remaining = new Map<string, string>()
    for (const item of data.template.items) {
      if (item.id.startsWith('c-')) remaining.set(item.id, item.kind)
    }
    if (data.attachments !== undefined) {
      if (!Array.isArray(data.attachments)) return false
      const indices = new Set<number>()
      for (const link of data.attachments) {
        if (!cardKeys(link, ['id', 'index']) || !remaining.has(link.id) || !Number.isSafeInteger(link.index) ||
          link.index < 0 || link.index > 2147483647 || indices.has(link.index)) return false
        if (photos !== undefined && (typeof photos[link.index] !== 'string' ||
          !photos[link.index].startsWith('4_'))) return false
        indices.add(link.index)
      }
    }
    for (const field of data.values) {
      if (!cardKeys(field, ['id', 'text'])) return false
      const kind = remaining.get(field.id)
      if (!kind || !validStoredValue(kind, field.text)) return false
      remaining.delete(field.id)
    }
    return true
  } catch (_) {
    return false
  }
}

export function cardPhotoOwners(cards: string): Map<number, string> {
  const owners = new Map<number, string>()
  if (cards) {
    const data = JSON.parse(cards) as StoredCards
    if (data.attachments) {
      for (const item of data.attachments) owners.set(item.index, item.id)
    }
  }
  return owners
}

// 每个新位置对应一个原下标。合并前已存在的本地图使用 -1，不得错误认领归档图片。
export function remapCardPhotos(cards: string, indices: number[]): string {
  if (!cards) return cards
  const data = JSON.parse(cards) as StoredCards
  if (!data.attachments?.length) return cards
  const positions = new Map<number, number>()
  for (let i = 0; i < indices.length; i++) {
    if (indices[i] >= 0) positions.set(indices[i], i)
  }
  const links: StoredCardAttachment[] = []
  for (const link of data.attachments) {
    const position = positions.get(link.index)
    if (position !== undefined) links.push({ index: position, id: link.id })
  }
  data.attachments = links
  const value = JSON.stringify(data)
  if (!validCards(value)) throw new Error('Invalid remapped card snapshot')
  return value
}

// 搜索只使用普通自定义值。列与快照同一次写入，模板设置和隐私数据均不进入索引。
export function storedCardText(value: string): string {
  if (!value) return ''
  const data = JSON.parse(value) as StoredCards
  return data.values.map((field: StoredCardValue) => field.text).filter((text: string) => text.length > 0).join('\n')
}

export function validCardLibrary(value: string): boolean {
  if (value === '') return true
  if (typeof value !== 'string') return false
  try {
    const data = JSON.parse(value) as StoredCardLibrary
    if (!cardKeys(data, ['v', 'templates', 'defaultId', 'weekday', 'weekend', 'monthEnd', 'dates']) ||
      data.v !== 1 || !Array.isArray(data.templates) || !Array.isArray(data.dates)) return false
    const ids = new Set<string>()
    for (const template of data.templates) {
      if (!validStoredTemplate(template) || ids.has(template.id)) return false
      ids.add(template.id)
    }
    for (const id of [data.defaultId, data.weekday, data.weekend, data.monthEnd]) {
      if (id !== '' && !ids.has(id)) return false
    }
    const days = new Set<string>()
    for (const rule of data.dates) {
      if (!cardKeys(rule, ['day', 'id']) || !ids.has(rule.id) || typeof rule.day !== 'string' ||
        !/^\d{4}-\d{2}-\d{2}$/.test(rule.day) || dayKey(localDay(rule.day)) !== rule.day || days.has(rule.day)) {
        return false
      }
      days.add(rule.day)
    }
    return true
  } catch (_) {
    return false
  }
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
  cards: string = ''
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
    return !!this.cards || this.favorite || this.mood.length > 0 || this.tags.length > 0 || this.scored || this.score !== 0 || this.photos.length > 0 || this.fields.some((value: string) => value.trim().length > 0)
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
