import { relationalStore } from '@kit.ArkData'
import { JOURNAL_INDEX, Diary, DailyWeather, dayKey, localDay, previousDay } from '../model/Diary'
import { DatabaseHelper } from './DatabaseHelper'

export class DiaryStore {
  private db: DatabaseHelper = DatabaseHelper.getInstance()

  async open(context: Context): Promise<void> {
    await this.db.initialize(context)
    await this.db.getStore().executeSql(`CREATE TABLE IF NOT EXISTS diary (
      day TEXT PRIMARY KEY, plan TEXT NOT NULL, action TEXT NOT NULL,
      review TEXT NOT NULL, improve TEXT NOT NULL, weather TEXT NOT NULL,
      photos TEXT NOT NULL DEFAULT '[]', manual_plan INTEGER NOT NULL DEFAULT 0,
      journal TEXT NOT NULL DEFAULT '', score INTEGER NOT NULL DEFAULT 0)`)
    const columns = await this.db.getStore().querySql('PRAGMA table_info(diary)')
    const names: string[] = []
    try {
      while (columns.goToNextRow()) {
        names.push(columns.getString(1))
      }
    } finally {
      columns.close()
    }
    if (!names.includes('photos')) {
      await this.db.getStore().executeSql("ALTER TABLE diary ADD COLUMN photos TEXT NOT NULL DEFAULT '[]'")
    }
    if (!names.includes('manual_plan')) {
      await this.db.getStore().executeSql('ALTER TABLE diary ADD COLUMN manual_plan INTEGER NOT NULL DEFAULT 0')
    }
    if (!names.includes('journal')) {
      await this.db.getStore().executeSql("ALTER TABLE diary ADD COLUMN journal TEXT NOT NULL DEFAULT ''")
    }
    if (!names.includes('score')) {
      await this.db.getStore().executeSql('ALTER TABLE diary ADD COLUMN score INTEGER NOT NULL DEFAULT 0')
    }
    await this.db.getStore().executeSql(`CREATE TABLE IF NOT EXISTS daily_weather (
      day TEXT PRIMARY KEY, captured INTEGER NOT NULL, latitude REAL,
      longitude REAL, place TEXT NOT NULL, summary TEXT NOT NULL, source TEXT NOT NULL)`)
    await this.db.getStore().executeSql(
      'CREATE TABLE IF NOT EXISTS diary_schedule (id INTEGER PRIMARY KEY, last_day TEXT NOT NULL)')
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
      'SELECT captured, latitude, longitude, place, summary, source FROM daily_weather WHERE day = ?', [day])
    try {
      if (!rows.goToFirstRow()) return null
      const manual = rows.getString(5) === '手动'
      const item = new DailyWeather(new Date(rows.getLong(0)), manual ? 0 : rows.getDouble(1),
        manual ? 0 : rows.getDouble(2))
      item.day = day
      item.place = rows.getString(3)
      item.summary = rows.getString(4)
      item.source = rows.getString(5)
      return item
    } finally {
      rows.close()
    }
  }

  async record(item: DailyWeather): Promise<void> {
    await this.db.getStore().executeSql(
      'INSERT OR IGNORE INTO daily_weather VALUES (?, ?, ?, ?, ?, ?, ?)',
      [item.day, item.captured, item.latitude, item.longitude, item.place, item.summary, item.source])
    if (item.summary) {
      await this.db.getStore().executeSql(
        "UPDATE daily_weather SET summary = ?, source = ? WHERE day = ? AND captured = ? AND summary = ''",
        [item.summary, item.source, item.day, item.captured])
    }
  }

  async saveManual(item: DailyWeather): Promise<void> {
    await this.db.getStore().executeSql(
      "INSERT OR REPLACE INTO daily_weather VALUES (?, ?, NULL, NULL, ?, ?, '手动')",
      [item.day, item.captured, item.place, item.summary])
  }

  async read(day: string): Promise<Diary> {
    const entry = new Diary(day)
    const rows = await this.db.getStore().querySql(
      `SELECT d.plan, d.action, d.review, d.improve, d.journal, d.weather, d.photos,
        d.manual_plan, COALESCE(prev.improve, '') AS previous_action, d.score
       FROM diary d LEFT JOIN diary prev ON prev.day = ? WHERE d.day = ?`, [previousDay(day), day])
    try {
      if (rows.goToFirstRow()) {
        entry.loadPlan(rows.getString(0), rows.getLong(7) === 1, rows.getString(8))
        for (let i = 1; i < entry.fields.length; i++) entry.fields[i] = rows.getString(i)
        entry.score = rows.getLong(9)
        entry.weather = rows.getString(5)
        entry.photos = JSON.parse(rows.getString(6)) as string[]
      }
      return entry
    } finally {
      rows.close()
    }
  }

  async save(entry: Diary): Promise<void> {
    const values: relationalStore.ValuesBucket = {
      // 自动计划在读取时从前一天推导，补写或修改 A 后仍能同步。
      day: entry.day, plan: entry.manualPlan ? entry.fields[0] : '', action: entry.fields[1],
      review: entry.fields[2], improve: entry.fields[3], weather: entry.weather,
      photos: JSON.stringify(entry.photos), manual_plan: entry.manualPlan ? 1 : 0,
      journal: entry.fields[JOURNAL_INDEX], score: entry.score
    }
    await this.db.getStore().insert('diary', values, relationalStore.ConflictResolution.ON_CONFLICT_REPLACE)
  }

  async exportDays(prefix: string): Promise<string[]> {
    const days: string[] = []
    const rows = await this.db.getStore().querySql(
      'SELECT day FROM diary WHERE day LIKE ? AND day <= ? ORDER BY day', [prefix + '%', dayKey(new Date())])
    try {
      while (rows.goToNextRow()) days.push(rows.getString(0))
      return days
    } finally {
      rows.close()
    }
  }

  async recent(): Promise<string[]> {
    const days: string[] = []
    const rows = await this.db.getStore().querySql(
      'SELECT day FROM diary WHERE day <= ? ORDER BY day DESC LIMIT 14', [dayKey(new Date())])
    try {
      while (rows.goToNextRow()) days.push(rows.getString(0))
      return days
    } finally {
      rows.close()
    }
  }
}
