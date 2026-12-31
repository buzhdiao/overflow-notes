import { relationalStore } from '@kit.ArkData'
import { util } from '@kit.ArkTS'
import { validScore, DIARY_SECTIONS, JOURNAL_INDEX, Diary, DailyWeather, dayKey, localDay } from '../model/Diary'
import { DiaryStore } from '../database/DiaryStore'

export class DiaryMerge {
  private tx: relationalStore.Transaction
  private store: DiaryStore
  private last: string = ''
  private skip: boolean = false
  reviewsRead: number = 0
  conflicts: number = 0
  skipConflicts: boolean
  notesRead: number = 0
  missing: number = 0
  imported: number = 0
  skipped: number = 0

  constructor(tx: relationalStore.Transaction, store: DiaryStore, skipConflicts: boolean = false) {
    this.skipConflicts = skipConflicts
    this.tx = tx
    this.store = store
  }

  transaction(): relationalStore.Transaction {
    return this.tx
  }

  async begin(entry: Diary): Promise<void> {
    const day = entry.day
    if (entry.score === undefined) entry.score = 0
    if (entry.scored === undefined) entry.scored = entry.score !== 0
    if (typeof entry.scored !== 'boolean' || (!entry.scored && entry.score !== 0) ||
      !/^\d{4}-\d{2}-\d{2}$/.test(day) || dayKey(localDay(day)) !== day || day <= this.last ||
      !validScore(entry.score) || !Array.isArray(entry.fields) || entry.fields.length !== DIARY_SECTIONS.length ||
      entry.fields.some((value: string) => typeof value !== 'string') ||
      typeof entry.manualPlan !== 'boolean' || typeof entry.weather !== 'string') {
      throw new Error('Invalid diary record')
    }
    this.last = day
    const existing = await this.store.read(day)
    this.skip = existing.scored || existing.score !== 0 || existing.manualPlan || existing.fields.slice(1).some((text: string) => text.length > 0) ||
      existing.photos.length > 0
    if (this.skip) this.skipped++
    else this.imported++
  }

  async photoPart(name: string, part: number, data: Uint8Array): Promise<void> {
    if (!this.skip) {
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

  async finish(entry: Diary, observation: DailyWeather | null): Promise<void> {
    if (observation && (observation.day !== entry.day || !Number.isSafeInteger(observation.captured) ||
      typeof observation.place !== 'string' || typeof observation.summary !== 'string' ||
      typeof observation.source !== 'string' || (observation.source !== '手动' &&
        (!Number.isFinite(observation.latitude) || !Number.isFinite(observation.longitude) ||
          Math.abs(observation.latitude) > 90 || Math.abs(observation.longitude) > 180)))) {
      throw new Error('Invalid weather data')
    }
    if (this.skip) return
    await this.tx.execute(`INSERT OR REPLACE INTO diary
      (day, plan, action, review, improve, journal, score, is_scored, photos, manual_plan, weather)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, COALESCE(NULLIF((SELECT weather FROM diary WHERE day = ?), ''), ?))`,
      [entry.day, entry.manualPlan ? entry.fields[0] : '', entry.fields[1], entry.fields[2], entry.fields[3],
        entry.fields[JOURNAL_INDEX], entry.score, entry.scored ? 1 : 0,
        JSON.stringify(entry.photos), entry.manualPlan ? 1 : 0, entry.day, entry.weather])
    if (observation) {
      const manual = observation.source === '手动'
      await this.tx.execute('INSERT OR IGNORE INTO daily_weather VALUES (?, ?, ?, ?, ?, ?, ?)',
        [entry.day, observation.captured, manual ? null : observation.latitude, manual ? null : observation.longitude,
          observation.place, observation.summary, observation.source])
    }
  }
}
