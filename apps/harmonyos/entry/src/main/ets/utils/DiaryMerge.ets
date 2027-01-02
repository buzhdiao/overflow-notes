import { relationalStore } from '@kit.ArkData'
import { cryptoFramework } from '@kit.CryptoArchitectureKit'
import { photoBlocks } from '../common/DiaryPhotos'
import { util } from '@kit.ArkTS'
import { remapCardPhotos, cardPhotoOwners, storedCardText, validCards, previousDay, validScore, DIARY_SECTIONS, JOURNAL_INDEX, Diary, DailyWeather, dayKey, localDay } from '../model/Diary'
import { tasks, appendTask } from '../model/Tasks'
import { DiaryHistory } from '../database/DiaryHistory'
import { DiaryStore } from '../database/DiaryStore'

export class RestoreOptions {
  startDay: string = ''
  endDay: string = ''
  diaries: boolean = true
  reviews: boolean = true
  privateDiary: boolean = true
  notebooks: boolean = true
  bookName: string = ''
  preview: boolean = false
  restoreRemoved: boolean = false
  fillFields: boolean = false
  fillPhotos: boolean = false
  fillScore: boolean = false
  fillMetadata: boolean = false
}

export function checkRestoreRange(options: RestoreOptions): void {
  for (const day of [options.startDay, options.endDay]) {
    if (day !== '' && (typeof day !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(day) ||
      dayKey(localDay(day)) !== day)) throw new Error('Invalid restore date')
  }
  if (options.startDay && options.endDay && options.startDay > options.endDay) {
    throw new Error('Invalid restore range')
  }
}

export interface StoredDay {
  entry: Diary
  observation: DailyWeather | null
  missing?: number
}

function normalizeEntry(entry: Diary): void {
  if (Array.isArray(entry.fields) && entry.fields.length === 5) entry.fields.push('', '', '')
  if (entry.cards === undefined) entry.cards = ''
  if (!validCards(entry.cards, entry.photos)) throw new Error('Invalid card snapshot')
  if (entry.score === undefined) entry.score = 0
  if (entry.scored === undefined) entry.scored = entry.score !== 0
  if (entry.mood === undefined) entry.mood = ''
  if (entry.tags === undefined) entry.tags = []
  if (entry.favorite === undefined) entry.favorite = false
  if (entry.removed === undefined) entry.removed = false
  if (typeof entry.scored !== 'boolean' || (!entry.scored && entry.score !== 0) ||
    typeof entry.day !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(entry.day) || dayKey(localDay(entry.day)) !== entry.day ||
    !validScore(entry.score) || !Array.isArray(entry.fields) || entry.fields.length !== DIARY_SECTIONS.length ||
    entry.fields.some((value: string) => typeof value !== 'string') || typeof entry.mood !== 'string' ||
    !Array.isArray(entry.tags) || entry.tags.some((value: string) => typeof value !== 'string') ||
    typeof entry.favorite !== 'boolean' || entry.removed !== false || !Array.isArray(entry.photos) ||
    typeof entry.manualPlan !== 'boolean' || typeof entry.weather !== 'string') throw new Error('Invalid diary record')
}

function normalizeWeather(day: string, item: DailyWeather): void {
  if (item.offsetMinutes === undefined) item.offsetMinutes = -new Date(item.captured).getTimezoneOffset()
  if (item.observed === undefined) item.observed = 0
  if (item.temperature === undefined) item.temperature = null
  if (item.status === undefined) item.status = 'legacy'
  if (item.day !== day || !Number.isSafeInteger(item.captured) || !Number.isSafeInteger(item.observed) ||
    !Number.isInteger(item.offsetMinutes) || Math.abs(item.offsetMinutes) > 14 * 60 ||
    (item.temperature !== null && !Number.isFinite(item.temperature)) || typeof item.status !== 'string' ||
    typeof item.place !== 'string' || typeof item.summary !== 'string' || typeof item.source !== 'string' ||
    (item.source !== '手动' && (!Number.isFinite(item.latitude) || !Number.isFinite(item.longitude) ||
      Math.abs(item.latitude) > 90 || Math.abs(item.longitude) > 180))) throw new Error('Invalid weather data')
}

export class DiaryMerge {
  private tx: relationalStore.Transaction
  private store: DiaryStore
  private missingSource: boolean = false
  private last: string = ''
  private local: Diary = new Diary('')
  private skip: boolean = false
  private originals: Set<string> = new Set()
  private duplicates: Set<string> = new Set()
  private adoptCards: boolean = false
  private photoIndex: number = 0
  private owners: Map<number, string> = new Map()
  private cardPhotos: Map<string, string> = new Map()
  private pendingName: string = ''
  private pendingHash?: cryptoFramework.Md
  private selected: boolean = false
  readonly options: RestoreOptions
  private removed: number = 0
  private pictures: number = 0
  private weather: number = 0
  private filled: number = 0
  reviewsRead: number = 0
  reviewsAdded: number = 0
  notesAdded: number = 0
  private photosAdded: number = 0
  conflicts: number = 0
  skipConflicts: boolean
  notesRead: number = 0
  missing: number = 0
  imported: number = 0
  skipped: number = 0

  constructor(tx: relationalStore.Transaction, store: DiaryStore, skipConflicts: boolean = false,
    options: RestoreOptions = new RestoreOptions()) {
    this.options = options
    this.skipConflicts = skipConflicts || options.preview
    this.tx = tx
    this.store = store
  }

  inRange(day: string): boolean {
    return (!this.options.startDay || day >= this.options.startDay) &&
      (!this.options.endDay || day <= this.options.endDay)
  }

  transaction(): relationalStore.Transaction {
    return this.tx
  }

  async recordCount(notes: boolean): Promise<number> {
    const rows = await this.tx.querySql(notes ? 'SELECT COUNT(*) FROM notes' : 'SELECT COUNT(*) FROM diary_reviews')
    try {
      if (!rows.goToFirstRow()) throw new Error('Missing count')
      return rows.getLong(0)
    } finally {
      rows.close()
    }
  }

  private additions(label: string, read: number, added: number): string {
    if (!read) return ''
    return '\n' + label + (this.options.preview ? '预计新增 ' : '新增 ') + added + ' 篇，保留本地 ' +
      (read - added) + ' 篇'
  }

  summary(): string {
    const result = this.options.preview ?
      '检查通过，共 ' + (this.imported + this.skipped) + ' 天、' + this.pictures + ' 张图片。默认导入 ' +
        this.imported + ' 天，保留本地 ' + this.skipped + ' 天（含已删除 ' + this.removed + ' 天）' :
      '导入 ' + this.imported + ' 天，保留本地 ' + this.skipped + ' 天'
    return result + (this.filled ? '，补全 ' + this.filled + ' 天' : '') +
      (this.weather ? '，补充天气 ' + this.weather + ' 天' : '') +
      (this.conflicts ? (this.options.preview ? '，存在 ' : '，跳过 ') + this.conflicts + ' 个冲突加密区' : '') +
      this.additions('复盘', this.reviewsRead, this.reviewsAdded) +
      this.additions('笔记', this.notesRead, this.notesAdded) +
      (!this.options.preview && this.pictures ? '\n图片新增 ' + this.photosAdded + ' 张，跳过 ' +
        (this.pictures - this.photosAdded) + ' 张' : '') +
      (this.missing ? '，原包缺少 ' + this.missing + ' 张图片' : '')
  }

  async begin(entry: Diary): Promise<void> {
    normalizeEntry(entry)
    if (entry.day <= this.last) throw new Error('Invalid day order')
    this.missingSource = previousDay(entry.day) !== this.last || !this.selected
    this.last = entry.day
    this.selected = this.options.diaries && this.inRange(entry.day)
    if (!this.selected) return
    const existing = await this.store.read(entry.day, undefined, this.tx)
    this.local = existing
    if (existing.removed) this.removed++
    this.skip = existing.removed ? !this.options.restoreRemoved :
      !!existing.cards || existing.scored || existing.score !== 0 || existing.manualPlan || !!existing.planSnapshot || existing.mood.length > 0 ||
      existing.favorite || existing.tags.length > 0 || existing.photos.length > 0 ||
      existing.fields.slice(1).some((text: string) => text.length > 0)
    this.adoptCards = !!entry.cards && !existing.cards && this.options.fillFields
    this.photoIndex = 0
    this.owners = cardPhotoOwners(entry.cards)
    this.cardPhotos.clear()
    this.originals.clear()
    this.duplicates.clear()
    if (this.skip && !existing.removed && this.options.fillPhotos) {
      const owners = cardPhotoOwners(existing.cards)
      for (let i = 0; i < existing.photos.length; i++) {
        const name = existing.photos[i]
        const hash = cryptoFramework.createMd('SHA256')
        const count = await photoBlocks(name, async (bytes: Uint8Array) => { await hash.update({ data: bytes }) })
        if (count) this.originals.add((owners.get(i) || name[0]) + ':' + (await hash.digest()).data.join(','))
      }
    }
    if (this.skip) this.skipped++
    else this.imported++
  }

  private acceptPhoto(name: string): boolean {
    return !this.skip || (!this.local.removed && this.options.fillPhotos && !this.duplicates.has(name) &&
      (this.adoptCards || !this.cardPhotos.has(name)))
  }

  // 导入时为每张图分配新 ID。补图按栏目和原始字节判重，保留本地图以及不同栏目的相同图片。
  private async finishPhoto(): Promise<void> {
    const hash = this.pendingHash
    if (!hash) return
    this.pendingHash = undefined
    const key = (this.cardPhotos.get(this.pendingName) || this.pendingName[0]) + ':' + (await hash.digest()).data.join(',')
    if (this.originals.has(key)) {
      this.duplicates.add(this.pendingName)
      if (!this.options.preview) {
        await this.tx.execute('DELETE FROM diary_images WHERE name=?', [this.pendingName])
      }
    } else {
      this.originals.add(key)
    }
  }

  async photoPart(name: string, part: number, data: Uint8Array): Promise<void> {
    if (!this.selected) return
    if (part === 0) {
      await this.finishPhoto()
      this.pictures++
      const owner = this.owners.get(this.photoIndex++)
      if (owner) this.cardPhotos.set(name, owner)
      if (this.skip && this.acceptPhoto(name)) {
        this.pendingName = name
        this.pendingHash = cryptoFramework.createMd('SHA256')
      }
    }
    if (this.pendingHash) await this.pendingHash.update({ data: data })
    if (this.acceptPhoto(name) && !this.options.preview) {
      await this.tx.execute('INSERT INTO diary_images(name, part, data) VALUES (?, ?, ?)', [name, part, data])
    }
  }

  async photo(index: number, photos: string[], read: () => Promise<Uint8Array>): Promise<void> {
    const name = index + '_' + util.generateRandomUUID()
    let part = 0
    let lastSize = 0
    while (true) {
      const data = await read()
      if (!data.length) break
      if (data.length > 192 * 1024 || (part && lastSize !== 192 * 1024)) throw new Error('Invalid photo')
      await this.photoPart(name, part, data)
      lastSize = data.length
      part++
    }
    if (!part) throw new Error('Empty photo')
    photos.push(name)
  }

  private fill(source: Diary): boolean {
    let changed = false
    if (this.options.fillFields) {
      for (let i = 0; i < source.fields.length; i++) {
        if (this.local.fields[i] || !source.fields[i]) continue
        // 手动清空计划也属于有效选择，不能重新打开继承。
        if (i === 0 && (this.local.manualPlan || !source.manualPlan)) continue
        this.local.fields[i] = source.fields[i]
        if (i === 0) this.local.manualPlan = true
        changed = true
      }
    }
    if (this.options.fillScore && !this.local.scored && source.scored) {
      this.local.score = source.score
      this.local.scored = true
      changed = true
    }
    if (this.options.fillMetadata) {
      if (!this.local.mood && source.mood) {
        this.local.mood = source.mood
        changed = true
      }
      if (!this.local.favorite && source.favorite) {
        this.local.favorite = true
        changed = true
      }
      const seen = new Set<string>(this.local.tags)
      for (const tag of source.tags) {
        if (!tag.trim() || seen.has(tag.trim())) continue
        seen.add(tag.trim())
        this.local.tags.push(tag.trim())
        changed = true
      }
    }
    // 已有模板保留原样；采用源快照时只绑定实际补入的照片。
    const indices = this.local.photos.map(() => -1)
    const extra = source.photos.filter((name: string, index: number) => {
      if (!this.acceptPhoto(name)) return false
      indices.push(index)
      return true
    })
    if (this.adoptCards) {
      this.local.cards = remapCardPhotos(source.cards, indices)
      changed = true
    }
    if (extra.length) {
      this.photosAdded += extra.length
      this.local.photos = this.local.photos.concat(extra)
      changed = true
    }
    return changed
  }

  // 仅接收可从归档中可见的 P 逐项复原的延期任务。来源日期没有随包导入时才需要保留副本。
  private async restoreIncoming(entry: Diary, apply: boolean): Promise<string> {
    if (entry.incoming === undefined) return entry.fields[0]
    if (!Array.isArray(entry.incoming) || typeof entry.inherited !== 'string') throw new Error('Invalid plan')
    let visible = entry.inherited
    for (const record of entry.incoming) {
      if (typeof record.raw !== 'string' || /[\r\n]/.test(record.raw) || typeof record.source !== 'string' ||
        dayKey(localDay(record.source)) !== record.source || record.source >= entry.day) throw new Error('Invalid source')
      const item = tasks(record.raw)[0]
      if (!item || item.due !== entry.day || !Number.isSafeInteger(item.count)) throw new Error('Invalid task')
      const next = appendTask(visible, item.text, item.count)
      if (next === visible) throw new Error('Duplicate task')
      visible = next
      if (apply) await this.tx.execute(`INSERT OR IGNORE INTO diary_incoming(source,target,task)
        SELECT ?,?,? WHERE NOT EXISTS (SELECT 1 FROM diary WHERE day=? AND
          (removed=1 OR manual_plan=1 OR plan<>''))`, [record.source, entry.day, record.raw, record.source])
    }
    if (visible !== entry.fields[0]) throw new Error('Invalid plan')
    return entry.inherited
  }

  async finish(entry: Diary, observation: DailyWeather | null): Promise<void> {
    await this.finishPhoto()
    if (observation !== null && observation !== undefined) normalizeWeather(entry.day, observation)
    // 排除的条目仍需检查日期、图片块、天气和延期来源，禁止跳过归档校验。
    if (!this.selected || (this.skip && this.local.removed)) {
      await this.restoreIncoming(entry, false)
      return
    }
    const localWeather = await this.store.observation(entry.day)
    const weatherMissing = !localWeather || (!localWeather.summary && localWeather.source !== '手动')
    const addObservation = weatherMissing && observation && (!localWeather || !!observation.summary)
    const addText = !this.local.weather && weatherMissing && !!entry.weather
    if (addObservation || addText) this.weather++
    if (addObservation && observation) {
      const manual = observation.source === '手动'
      await this.tx.execute(`INSERT OR REPLACE INTO daily_weather
        (day,captured,latitude,longitude,place,summary,source,offset_minutes,observed,temperature,status)
        VALUES (?,?,?,?,?,?,?,?,?,?,?)`,
        [entry.day, observation.captured, manual ? null : observation.latitude, manual ? null : observation.longitude,
          observation.place, observation.summary, observation.source, observation.offsetMinutes, observation.observed,
          observation.temperature, observation.status])
    }
    // 补齐自动 P 时只恢复缺失的来源，不能把可见文本固化成手动计划。
    let snapshot = this.skip ? this.local.planSnapshot : ''
    let addedPlan = false
    const fillPlan = this.options.fillFields && !this.local.manualPlan && !this.local.fields[0]
    const applyPlan = !entry.manualPlan && (!this.skip || fillPlan)
    const base = await this.restoreIncoming(entry, applyPlan)
    if (applyPlan) {
      if (this.missingSource && base) {
        const previous = await this.store.read(previousDay(entry.day), undefined, this.tx)
        if (!previous.removed && !previous.fields[3]) snapshot = base
      }
      if (this.skip) {
        addedPlan = !!snapshot || (!!entry.incoming?.length &&
          !!(await this.store.read(entry.day, undefined, this.tx)).fields[0])
      }
    }
    if (this.skip && !this.fill(entry) && !addedPlan) {
      if (addText) await this.tx.execute("UPDATE diary SET weather=? WHERE day=? AND weather=''", [entry.weather, entry.day])
      return
    }
    if (this.skip) {
      await DiaryHistory.beforeMerge(this.tx, entry.day)
      this.filled++
    } else {
      this.photosAdded += entry.photos.length
    }
    const result = this.skip ? this.local : entry
    if (!validCards(result.cards, result.photos)) throw new Error('Invalid merged card photos')
    const weather = addText ? entry.weather : this.local.weather
    await this.tx.execute(`INSERT OR REPLACE INTO diary
      (day,plan,action,review,improve,journal,score,is_scored,photos,manual_plan,weather,mood,tags,favorite,removed,plan_snapshot,positives,negatives,lessons,cards,card_text)
      VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,0,?,?,?,?,?,?)`,
      [result.day, result.manualPlan ? result.fields[0] : '', result.fields[1], result.fields[2], result.fields[3],
        result.fields[JOURNAL_INDEX], result.score, result.scored ? 1 : 0, JSON.stringify(result.photos),
        result.manualPlan ? 1 : 0, weather, result.mood, JSON.stringify(result.tags), result.favorite ? 1 : 0, result.manualPlan ? '' : snapshot,
        result.fields[5], result.fields[6], result.fields[7], result.cards, storedCardText(result.cards)])
  }
}
