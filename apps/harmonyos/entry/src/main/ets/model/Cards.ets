import { StoredCardAttachment, Diary, DIARY_ORDER, DIARY_SECTIONS, localDay, validCards, validCardLibrary } from './Diary'
import { tasks, PlanItem } from './Tasks'

export const CARD_KINDS: string[] = ['text', 'check', 'number', 'rating', 'habit', 'time', 'progress',
  'question', 'mood', 'table', 'link', 'photo']
export const CARD_LABELS: string[] = ['正文', '清单', '数字', '评分', '习惯', '时间', '进度', '问答', '心情', '表格', '链接', '图片']
export const CARD_COLORS: string[] = ['default', 'blue', 'green', 'orange', 'purple']

export class CardItem {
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
  carry?: string
  days?: string
  hidden?: boolean
  collapsed?: boolean
  stats?: boolean

  constructor(id: string, title: string, kind: string = 'text') {
    this.id = id
    this.title = title
    this.kind = kind
  }
}

export class CardTemplate {
  id: string
  name: string
  version: number = 1
  items: CardItem[]

  constructor(id: string, name: string, items: CardItem[] = []) {
    this.id = id
    this.name = name
    this.items = items
  }
}

export class CardRule {
  day: string
  id: string

  constructor(day: string, id: string) {
    this.day = day
    this.id = id
  }
}

export class CardLibrary {
  v: number = 1
  templates: CardTemplate[] = []
  defaultId: string = ''
  weekday: string = ''
  weekend: string = ''
  monthEnd: string = ''
  dates: CardRule[] = []
}

export class CardValue {
  id: string
  text: string

  constructor(id: string, text: string) {
    this.id = id
    this.text = text
  }
}

export class CardSnapshot {
  v: number = 1
  template: CardTemplate
  values: CardValue[] = []
  attachments?: StoredCardAttachment[]

  constructor(template: CardTemplate) {
    this.template = template
  }
}

export function builtInCards(indices: number[]): CardItem[] {
  return indices.map((index: number) => new CardItem(String(index), DIARY_SECTIONS[index]))
}

export function numericCard(kind: string): boolean {
  return ['number', 'progress', 'rating'].includes(kind)
}

function presetItem(id: string, title: string, kind: string, unit: string = ''): CardItem {
  const item = new CardItem('c-' + id, title, kind)
  if (unit) item.unit = unit
  item.stats = true
  if (kind === 'check') item.carry = 'unfinished'
  return item
}

export function standardCards(): CardTemplate {
  return new CardTemplate('daily', '标准 PDCA', builtInCards(DIARY_ORDER))
}

export function defaultCards(): CardLibrary {
  const library = new CardLibrary()
  library.defaultId = 'daily'
  library.templates = [
    standardCards(),
    new CardTemplate('simple', '极简日记', builtInCards([4])),
    new CardTemplate('work', '工作管理', builtInCards([0, 1, 2, 3]).concat([
      presetItem('check', '待办', 'check'), presetItem('progress', '进度', 'progress', '%')])),
    new CardTemplate('growth', '个人成长', builtInCards([5, 6, 7]).concat([
      presetItem('reading', '阅读', 'number', '分钟')])),
    new CardTemplate('life', '生活记录', builtInCards([4]).concat([
      presetItem('mood', '心情', 'mood'), presetItem('exercise', '运动', 'habit'),
      presetItem('water', '饮水', 'number', 'ml')])),
    new CardTemplate('night', '睡前复盘', builtInCards([4, 5, 6, 7]).concat([
      presetItem('sleep', '睡眠', 'number', '小时'), presetItem('energy', '精力', 'number', '分')]))
  ]
  return library
}

export function readLibrary(text: string): CardLibrary {
  if (!text) return defaultCards()
  if (!validCardLibrary(text)) throw new Error('模板库格式有误')
  return JSON.parse(text) as CardLibrary
}

export function copyTemplate(template: CardTemplate): CardTemplate {
  return JSON.parse(JSON.stringify(template)) as CardTemplate
}

export function importTemplate(text: string): CardTemplate {
  const library = new CardLibrary()
  if (text.length > 262144) throw new Error('模板过大')
  const item = JSON.parse(text) as CardTemplate
  library.templates = [item]
  if (!validCardLibrary(JSON.stringify(library))) throw new Error('模板格式错误或含日记数据')
  return item
}

export function selectTemplate(library: CardLibrary, day: string): CardTemplate {
  const date = localDay(day)
  const weekday = date.getDay()
  const month = date.getMonth()
  date.setDate(date.getDate() + 1)
  const ids = [library.dates.find((rule: CardRule) => rule.day === day)?.id ?? '',
    date.getMonth() === month ? '' : library.monthEnd,
    weekday === 0 || weekday === 6 ? library.weekend : library.weekday, library.defaultId]
  for (const id of ids) {
    const template = library.templates.find((item: CardTemplate) => item.id === id)
    if (template) return template
  }
  return standardCards()
}

export function cardText(snapshot: CardSnapshot | null, id: string): string {
  return snapshot?.values.find((value: CardValue) => value.id === id)?.text ?? ''
}

export function cardData(text: string): CardSnapshot | null {
  if (!text) return null
  if (!validCards(text)) throw new Error('日记卡片损坏')
  return JSON.parse(text) as CardSnapshot
}

export function encodeCards(snapshot: CardSnapshot): string {
  const value = JSON.stringify(snapshot)
  if (!validCards(value)) throw new Error('请检查卡片格式、数量和总长度')
  return value
}

export function setCardText(snapshot: CardSnapshot, id: string, text: string): CardSnapshot {
  const result = new CardSnapshot(snapshot.template)
  if (snapshot.attachments) result.attachments = snapshot.attachments.slice()
  result.values = snapshot.values.filter((row: CardValue) => row.id !== id)
  result.values.push(new CardValue(id, text))
  return result
}

function initialText(item: CardItem, yesterday: CardSnapshot | null): string {
  const old = yesterday?.template.items.find((row: CardItem) => row.id === item.id)
  const previous = old?.kind === item.kind ? cardText(yesterday, item.id) : ''
  if (previous && item.carry === 'copy') return previous
  if (previous && item.carry === 'unfinished') {
    const open = tasks(previous).filter((row: PlanItem) => row.state === ' ')
    if (open.length) return open.map((row: PlanItem) => row.raw).join('\n')
  }
  return item.seed ?? ''
}

// 布局替换只变更定义。被移除的自定义项、带文字或图片的旧栏目继续保存在本日快照中。
export function applyTemplate(entry: Diary, current: CardSnapshot, template: CardTemplate,
  yesterday: CardSnapshot | null): CardSnapshot {
  const next = new CardSnapshot(copyTemplate(template))
  next.values = current.values.slice()
  if (current.attachments) next.attachments = current.attachments.slice()
  const unbound = cardPhotos(current, entry.photos, '')
  const known = new Set<string>()
  for (const item of current.template.items.concat(builtInCards(DIARY_ORDER))) {
    if (known.has(item.id)) continue
    known.add(item.id)
    const replacement = next.template.items.find((row: CardItem) => row.id === item.id)
    if (replacement) {
      if (replacement.kind !== item.kind) throw new Error('同一张卡片不能更改类型')
      continue
    }
    if (!item.id.startsWith('c-') && !entry.fields[Number(item.id)] &&
      !unbound.some((name: string) => name.startsWith(item.id + '_'))) continue
    const hidden = JSON.parse(JSON.stringify(item)) as CardItem
    hidden.hidden = true
    next.template.items.push(hidden)
  }
  if (next.template.items.length > 64) throw new Error('保留已有内容后超过 64 张卡片')
  for (const item of next.template.items) {
    if (item.hidden || !item.id.startsWith('c-') || next.values.some((v: CardValue) => v.id === item.id)) continue
    const text = initialText(item, yesterday)
    if (text) next.values.push(new CardValue(item.id, text))
  }
  encodeCards(next)
  return next
}

export function openCards(entry: Diary, library: CardLibrary, yesterday: CardSnapshot | null): CardSnapshot {
  const saved = cardData(entry.cards)
  if (saved) return saved
  const original = new CardSnapshot(standardCards())
  if (entry.removed || entry.manualPlan || entry.scored || entry.score || entry.photos.length || entry.mood ||
    entry.tags.length || entry.favorite || entry.fields.slice(1).some((field: string) => field.length > 0)) return original
  // 频率仅在首次自动套用时解析，绝不改写模板库或重新隐藏手动恢复的卡片。
  const selected = copyTemplate(selectTemplate(library, entry.day))
  const weekday = String(localDay(entry.day).getDay() || 7)
  for (const item of selected.items) {
    if (item.days && !item.days.includes(weekday)) item.hidden = true
  }
  return applyTemplate(entry, original, selected, yesterday)
}

export const CARD_WEEK: string[] = ['一', '二', '三', '四', '五', '六', '日']

export function toggleCardDay(days: string, day: number): string {
  const selected = days === '1234567' ? '' : days
  let next = ''
  for (let i = 1; i <= 7; i++) {
    if (selected.includes(String(i)) !== (day === i)) next += String(i)
  }
  return next === '1234567' ? '' : next
}

export function cardFrequency(item: CardItem): string {
  if (!item.days || item.days === '1234567') return '每天'
  if (item.days === '12345') return '周一至周五'
  if (item.days === '67') return '周末'
  return '周' + item.days.split('').map((day: string) => CARD_WEEK[Number(day) - 1]).join('、')
}

export function cardGroups(template: CardTemplate): string[] {
  const result: string[] = []
  for (const item of template.items) {
    if (item.group && !result.includes(item.group)) result.push(item.group)
  }
  return result
}

export function moveCard(items: CardItem[], index: number, step: number, group: boolean): CardItem[] {
  if (index < 0 || index >= items.length) return items
  const label = items[index].group
  if (!label || !group) {
    if (index + step < 0 || index + step >= items.length) return items
    const result = items.slice()
    result.splice(index, 1)
    result.splice(index + step, 0, items[index])
    return result
  }
  const block = items.filter((item: CardItem) => item.group === label)
  const rest = items.filter((item: CardItem) => item.group !== label)
  const position = items.findIndex((item: CardItem) => item.group === label)
  let dest = Math.max(0, Math.min(rest.length, position + step))
  const neighbor = rest[step < 0 ? dest : dest - 1]?.group
  if (neighbor) {
    while (step < 0 && dest > 0 && rest[dest - 1].group === neighbor) dest--
    while (step > 0 && dest < rest.length && rest[dest].group === neighbor) dest++
  }
  return rest.slice(0, dest).concat(block, rest.slice(dest))
}

export function cardTint(color: string, fallback: string, dark: boolean): string {
  const index = CARD_COLORS.indexOf(color) - 1
  if (index < 0) return fallback
  return dark ? ['#93C5FD', '#86EFAC', '#FDBA74', '#D8B4FE'][index] :
    ['#2459AB', '#247458', '#995613', '#7351AA'][index]
}

export class CardBack {
  close: () => void = () => {}
}

export function checkTemplate(template: CardTemplate): void {
  importTemplate(JSON.stringify(template))
  const preview = new CardSnapshot(template)
  for (const item of template.items) {
    if (item.id.startsWith('c-') && item.seed) preview.values.push(new CardValue(item.id, item.seed))
  }
  encodeCards(preview)
}

export function saveTemplate(library: CardLibrary, draft: CardTemplate): CardLibrary {
  const updated = JSON.parse(JSON.stringify(library)) as CardLibrary
  const next = copyTemplate(draft)
  next.name = next.name.trim()
  const index = updated.templates.findIndex((item: CardTemplate) => item.id === next.id)
  if (index >= 0) {
    next.version = updated.templates[index].version + 1
    updated.templates[index] = next
  } else {
    next.version = 1
    updated.templates.push(next)
  }
  checkTemplate(next)
  return updated
}

export function deleteTemplate(library: CardLibrary, id: string): CardLibrary {
  const updated = JSON.parse(JSON.stringify(library)) as CardLibrary
  updated.templates = updated.templates.filter((item: CardTemplate) => item.id !== id)
  updated.dates = updated.dates.filter((item: CardRule) => item.id !== id)
  if (updated.defaultId === id) updated.defaultId = ''
  if (updated.weekday === id) updated.weekday = ''
  if (updated.weekend === id) updated.weekend = ''
  if (updated.monthEnd === id) updated.monthEnd = ''
  return updated
}

export function addCardGroup(target: CardTemplate, items: CardItem[], group: string): CardTemplate {
  const next = copyTemplate(target)
  const incoming = JSON.parse(JSON.stringify(items)) as CardItem[]
  for (const item of incoming) {
    const existing = next.items.find((row: CardItem) => row.id === item.id)
    if (existing) {
      if (existing.kind !== item.kind) throw new Error('卡片类型冲突')
      existing.hidden = false
      existing.group = group
    } else {
      item.group = group
      item.hidden = false
      next.items.push(item)
    }
  }
  if (next.items.length > 64) throw new Error('卡片数量超出限制')
  if (group) {
    const block = next.items.filter((row: CardItem) => row.group === group)
    next.items = next.items.filter((row: CardItem) => row.group !== group).concat(block)
  }
  return next
}

// 自定义图片沿用 4_ 文件存储，按原始下标分配。没有绑定关系的旧图片仍归原栏目。
export function cardPhotos(snapshot: CardSnapshot, photos: string[], id: string): string[] {
  const bindings = new Map<number, string>()
  for (const row of snapshot.attachments ?? []) bindings.set(row.index, row.id)
  return photos.filter((_name: string, index: number) => (bindings.get(index) || '') === id)
}

export function attachPhotos(snapshot: CardSnapshot, id: string, start: number, count: number): CardSnapshot {
  const result = new CardSnapshot(snapshot.template)
  result.values = snapshot.values.slice()
  const bindings: StoredCardAttachment[] = snapshot.attachments?.slice() ?? []
  for (let index = start; index < start + count; index++) {
    const binding: StoredCardAttachment = { index: index, id: id }
    bindings.push(binding)
  }
  result.attachments = bindings
  encodeCards(result)
  return result
}

export function emptyCardIds(snapshot: CardSnapshot, entry: Diary): string[] {
  const withPhotos = new Set<string>()
  const bound = new Set<number>()
  for (const item of snapshot.attachments ?? []) {
    withPhotos.add(item.id)
    bound.add(item.index)
  }
  entry.photos.forEach((name: string, index: number) => {
    if (!bound.has(index)) withPhotos.add(name.split('_')[0])
  })
  return snapshot.template.items.filter((item: CardItem) => {
    if (item.hidden || withPhotos.has(item.id)) return false
    const text = item.id.startsWith('c-') ? cardText(snapshot, item.id) : entry.fields[Number(item.id)]
    return !text.trim()
  }).map((item: CardItem) => item.id)
}

export class CardEdit {
  id: string
  before: string
  after: string
  manual: boolean
  at: number

  constructor(id: string, before: string, after: string, manual: boolean, at: number) {
    this.id = id
    this.before = before
    this.after = after
    this.manual = manual
    this.at = at
  }
}

// 仅保留当前已解锁页面的一段编辑历史。连续按键合并，恢复计划时保留原继承状态。
export class CardUndo {
  past: CardEdit[] = []
  future: CardEdit[] = []
  private size: number = 0

  remember(id: string, before: string, after: string, manual: boolean, at: number = Date.now()): void {
    if (before === after) return
    const last = this.past[this.past.length - 1]
    if (!this.future.length && last && last.id === id && last.after === before && at - last.at < 650 &&
      (before.startsWith(after) || after.startsWith(before))) {
      this.size -= last.after.length
      last.after = after
      last.at = at
      this.size += after.length
    } else {
      this.past.push(new CardEdit(id, before, after, manual, at))
      this.size += before.length + after.length
    }
    this.future = []
    while (this.past.length > 1 && (this.past.length > 60 || this.size > 1048576)) {
      const dropped = this.past[0]
      this.size -= dropped.before.length + dropped.after.length
      this.past.shift()
    }
  }

  step(redo: boolean, apply: (item: CardEdit, value: string) => boolean): void {
    const stack = redo ? this.future : this.past
    const item = stack[stack.length - 1]
    if (!item || !apply(item, redo ? item.after : item.before)) return
    stack.pop()
    item.at = 0
    if (redo) this.past.push(item)
    else this.future.push(item)
    this.size += (redo ? 1 : -1) * (item.before.length + item.after.length)
  }
}
