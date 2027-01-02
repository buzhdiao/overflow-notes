import { appendTask, PlanItem } from '../model/Tasks'
import { deferredRange } from './DeferredPlan'
import { relationalStore } from '@kit.ArkData'
import { storedCardText, validCards, validCardLibrary, JOURNAL_INDEX, Diary, DailyWeather, dayKey, localDay, previousDay } from '../model/Diary'
import { DatabaseHelper } from './DatabaseHelper'

export class DiaryStore {
  private db: DatabaseHelper = DatabaseHelper.getInstance()

  async open(context: Context): Promise<void> {
    await this.db.initialize(context)
  }

  // 模板库仅存放在本机加密库。分段读写以避开结果集单行限制。
  async loadCardLibrary(): Promise<string> {
    const rows = await this.db.getStore().querySql('SELECT part,content FROM diary_card_library ORDER BY part')
    const parts: string[] = []
    try {
      while (rows.goToNextRow()) {
        if (rows.getLong(0) !== parts.length) throw new Error('Incomplete card library')
        parts.push(rows.getString(1))
      }
    } finally {
      rows.close()
    }
    const value = parts.join('')
    if (!validCardLibrary(value)) throw new Error('Invalid card library')
    return value
  }

  async saveCardLibrary(value: string): Promise<void> {
    if (!validCardLibrary(value)) throw new Error('Invalid card library')
    const tx = await this.db.getStore().createTransaction()
    try {
      await tx.execute('DELETE FROM diary_card_library')
      let offset = 0
      let part = 0
      while (offset < value.length) {
        let end = Math.min(offset + 65536, value.length)
        const code = value.charCodeAt(end - 1)
        if (end < value.length && code >= 0xD800 && code <= 0xDBFF) end--
        await tx.execute('INSERT INTO diary_card_library VALUES (?,?)', [part++, value.slice(offset, end)])
        offset = end
      }
      await tx.commit()
    } catch (_) {
      await tx.rollback()
      throw new Error('Card library save failed')
    }
  }

  async ensureDay(day: string): Promise<void> {
    await this.db.getStore().executeSql(
      "INSERT OR IGNORE INTO diary(day, plan, action, review, improve, weather) VALUES (?, '', '', '', '', '')", [day])
  }

  // 只补齐首次启用后的漏记日期，避免一次补写触发多年空白记录。
  async ensureThrough(today: string): Promise<void> {
    const rows = await this.db.getStore().querySql('SELECT last_day FROM diary_schedule WHERE id = 1')
    let first = today
    try {
      if (rows.goToFirstRow()) first = rows.getString(0)
    } finally {
      rows.close()
    }
    const cursor = localDay(first)
    while (dayKey(cursor) < today) {
      cursor.setDate(cursor.getDate() + 1)
      if (dayKey(cursor) < today) await this.ensureDay(dayKey(cursor))
    }
    await this.ensureDay(today)
    await this.db.getStore().executeSql('INSERT OR IGNORE INTO diary_schedule VALUES (1, ?)', [today])
    await this.db.getStore().executeSql('UPDATE diary_schedule SET last_day = ? WHERE last_day < ?', [today, today])
  }

  async observation(day: string): Promise<DailyWeather | null> {
    const rows = await this.db.getStore().querySql(
      'SELECT captured, latitude, longitude, place, summary, source, offset_minutes, observed, temperature, status FROM daily_weather WHERE day = ?', [day])
    try {
      if (!rows.goToFirstRow()) return null
      const manual = rows.getString(5) === '手动'
      const item = new DailyWeather(new Date(rows.getLong(0)), manual ? 0 : rows.getDouble(1),
        manual ? 0 : rows.getDouble(2))
      item.day = day
      item.place = rows.getString(3)
      item.summary = rows.getString(4)
      item.source = rows.getString(5)
      item.offsetMinutes = rows.getLong(6)
      item.observed = rows.getLong(7)
      item.temperature = rows.isColumnNull(8) ? null : rows.getDouble(8)
      item.status = rows.getString(9)
      return item
    } finally {
      rows.close()
    }
  }

  async record(item: DailyWeather): Promise<void> {
    await this.db.getStore().executeSql(
      'INSERT OR IGNORE INTO daily_weather VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [item.day, item.captured, item.latitude, item.longitude, item.place, item.summary, item.source,
        item.offsetMinutes, item.observed, item.temperature, item.status])
    if (item.summary || item.status === 'failed') {
      await this.db.getStore().executeSql(
        "UPDATE daily_weather SET summary=?, source=?, observed=?, temperature=?, status=? WHERE day=? AND captured=? AND summary='' AND source<>'手动'",
        [item.summary, item.source, item.observed, item.temperature, item.status, item.day, item.captured])
    }
  }

  async saveManual(item: DailyWeather): Promise<void> {
    await this.db.getStore().executeSql(
      "INSERT OR REPLACE INTO daily_weather VALUES (?, ?, NULL, NULL, ?, ?, '手动', ?, ?, ?, 'manual')",
      [item.day, item.captured, item.place, item.summary, item.offsetMinutes, item.observed, item.temperature])
  }

  // 导出日期按升序排列。一次取回该范围的延期来源，阅读页与归档共用同一份结果。
  async exportTasks(days: string[]): Promise<Map<string, PlanItem[]>> {
    if (!days.length) return new Map<string, PlanItem[]>()
    return deferredRange(this.db.getStore(), days[0], days[days.length - 1])
  }

  async read(day: string, delayed?: Map<string, PlanItem[]>, tx?: relationalStore.Transaction): Promise<Diary> {
    const entry = new Diary(day)
    const sql = `SELECT d.plan, d.action, d.review, d.improve, d.journal, d.weather, d.photos,
        d.manual_plan, COALESCE(prev.improve, '') AS previous_action, d.score, d.is_scored, d.mood, d.tags, d.favorite, d.removed, d.plan_snapshot, d.positives, d.negatives, d.lessons, d.cards
       FROM diary d LEFT JOIN diary prev ON prev.day = ? AND prev.removed=0 WHERE d.day = ?`
    const args = [previousDay(day), day]
    const rows = tx ? await tx.querySql(sql, args) : await this.db.getStore().querySql(sql, args)
    try {
      if (rows.goToFirstRow()) {
        entry.cards = rows.getString(19)
        entry.planSnapshot = rows.getString(15)
        entry.loadPlan(rows.getString(0), rows.getLong(7) === 1, rows.getString(8) || entry.planSnapshot)
        for (let i = 1; i <= JOURNAL_INDEX; i++) entry.fields[i] = rows.getString(i)
        for (let i = 0; i < 3; i++) entry.fields[5 + i] = rows.getString(16 + i)
        entry.score = rows.getLong(9)
        entry.scored = rows.getLong(10) === 1
        entry.mood = rows.getString(11)
        entry.tags = JSON.parse(rows.getString(12)) as string[]
        entry.favorite = rows.getLong(13) === 1
        entry.removed = rows.getLong(14) === 1
        entry.weather = rows.getString(5)
        entry.photos = JSON.parse(rows.getString(6)) as string[]
        if (!validCards(entry.cards, entry.photos)) throw new Error('Invalid card snapshot')
      }
    } finally {
      rows.close()
    }
    if (!entry.manualPlan && !entry.removed) {
      const range = delayed ?? await deferredRange(this.db.getStore(), day, day, tx)
      const incoming = range.get(day)
      if (incoming) {
        entry.inherited = entry.fields[0]
        entry.incoming = []
        for (const item of incoming) {
          const plan = appendTask(entry.fields[0], item.text, item.count)
          if (plan !== entry.fields[0]) entry.incoming.push({ source: item.sourceDay, raw: item.raw })
          entry.fields[0] = plan
        }
      }
    }
    return entry
  }

  async save(entry: Diary): Promise<void> {
    if (!validCards(entry.cards, entry.photos)) throw new Error('Invalid card snapshot')
    const values: relationalStore.ValuesBucket = {
      // 自动计划在读取时从前一天推导，补写或修改 A 后仍能同步。
      plan_snapshot: entry.manualPlan ? '' : entry.planSnapshot,
      cards: entry.cards, card_text: storedCardText(entry.cards), mood: entry.mood, tags: JSON.stringify(entry.tags), favorite: entry.favorite ? 1 : 0, removed: 0,
      day: entry.day, plan: entry.manualPlan ? entry.fields[0] : '', action: entry.fields[1],
      review: entry.fields[2], improve: entry.fields[3], weather: entry.weather,
      photos: JSON.stringify(entry.photos), manual_plan: entry.manualPlan ? 1 : 0,
      positives: entry.fields[5], negatives: entry.fields[6], lessons: entry.fields[7],
      journal: entry.fields[JOURNAL_INDEX], score: entry.score, is_scored: entry.scored || entry.score !== 0 ? 1 : 0
    }
    await this.db.getStore().insert('diary', values, relationalStore.ConflictResolution.ON_CONFLICT_REPLACE)
  }

  async exportDays(prefix: string): Promise<string[]> {
    const days: string[] = []
    const rows = await this.db.getStore().querySql(
      'SELECT day FROM diary WHERE removed=0 AND day LIKE ? AND day <= ? ORDER BY day', [prefix + '%', dayKey(new Date())])
    try {
      while (rows.goToNextRow()) days.push(rows.getString(0))
      return days
    } finally {
      rows.close()
    }
  }

  async recentPlaces(): Promise<string[]> {
    const rows = await this.db.getStore().querySql(
      "SELECT place FROM daily_weather WHERE place <> '' GROUP BY place ORDER BY MAX(captured) DESC LIMIT 5")
    const places: string[] = []
    try {
      while (rows.goToNextRow()) places.push(rows.getString(0))
      return places
    } finally {
      rows.close()
    }
  }
}
