import { relationalStore } from '@kit.ArkData'

async function columns(db: relationalStore.RdbStore, table: string): Promise<string[]> {
  const rows = await db.querySql('PRAGMA table_info(' + table + ')')
  const names: string[] = []
  try {
    while (rows.goToNextRow()) names.push(rows.getString(1))
    return names
  } finally {
    rows.close()
  }
}

// 每一步可重入。最后才发布版本号，升级中断后从已有列继续。
export async function migrateDiary(db: relationalStore.RdbStore): Promise<void> {
  await db.executeSql('CREATE TABLE IF NOT EXISTS diary_schema (id INTEGER PRIMARY KEY, version INTEGER NOT NULL)')
  const rows = await db.querySql('SELECT version FROM diary_schema WHERE id = 1')
  let version = 0
  try {
    if (rows.goToFirstRow()) version = rows.getLong(0)
  } finally {
    rows.close()
  }
  if (version > 2) throw new Error('Unsupported diary schema')
  if (version < 1) {
    const notes = await columns(db, 'notes')
    if (!notes.includes('type')) await db.executeSql("ALTER TABLE notes ADD COLUMN type TEXT DEFAULT 'note'")
    if (!notes.includes('card_style')) await db.executeSql("ALTER TABLE notes ADD COLUMN card_style TEXT DEFAULT ''")
    await db.executeSql(`CREATE TABLE IF NOT EXISTS diary (
      day TEXT PRIMARY KEY, plan TEXT NOT NULL, action TEXT NOT NULL,
      review TEXT NOT NULL, improve TEXT NOT NULL, weather TEXT NOT NULL)`)
    const names = await columns(db, 'diary')
    if (!names.includes('photos')) await db.executeSql("ALTER TABLE diary ADD COLUMN photos TEXT NOT NULL DEFAULT '[]'")
    if (!names.includes('manual_plan')) await db.executeSql('ALTER TABLE diary ADD COLUMN manual_plan INTEGER NOT NULL DEFAULT 0')
    if (!names.includes('journal')) await db.executeSql("ALTER TABLE diary ADD COLUMN journal TEXT NOT NULL DEFAULT ''")
    if (!names.includes('score')) await db.executeSql('ALTER TABLE diary ADD COLUMN score INTEGER NOT NULL DEFAULT 0')
    await db.executeSql(`CREATE TABLE IF NOT EXISTS daily_weather (
      day TEXT PRIMARY KEY, captured INTEGER NOT NULL, latitude REAL,
      longitude REAL, place TEXT NOT NULL, summary TEXT NOT NULL, source TEXT NOT NULL)`)
    await db.executeSql('CREATE TABLE IF NOT EXISTS diary_schedule (id INTEGER PRIMARY KEY, last_day TEXT NOT NULL)')
    await db.executeSql('INSERT OR IGNORE INTO diary_schema VALUES (1, 1)')
  }
  if (version < 2) {
    if (!(await columns(db, 'diary')).includes('is_scored')) {
      await db.executeSql('ALTER TABLE diary ADD COLUMN is_scored INTEGER NOT NULL DEFAULT 0')
    }
    await db.executeSql('UPDATE diary SET is_scored = 1 WHERE score <> 0')
    if (!(await columns(db, 'notes')).includes('deleted_at')) {
      await db.executeSql('ALTER TABLE notes ADD COLUMN deleted_at INTEGER NOT NULL DEFAULT 0')
    }
    await db.executeSql(`CREATE TABLE IF NOT EXISTS diary_reviews (
      kind TEXT NOT NULL, start_day TEXT NOT NULL, plan TEXT NOT NULL, action TEXT NOT NULL,
      review TEXT NOT NULL, improve TEXT NOT NULL, manual_plan INTEGER NOT NULL, PRIMARY KEY(kind,start_day))`)
    await db.executeSql(`CREATE TABLE IF NOT EXISTS diary_history (
      id INTEGER PRIMARY KEY AUTOINCREMENT, recorded INTEGER NOT NULL, removed INTEGER NOT NULL, day TEXT NOT NULL,
      plan TEXT, action TEXT, review TEXT, improve TEXT, weather TEXT, photos TEXT,
      manual_plan INTEGER, journal TEXT, score INTEGER, is_scored INTEGER)`)
    await db.executeSql('CREATE INDEX IF NOT EXISTS history_day ON diary_history(day,recorded)')
    await db.executeSql('UPDATE diary_schema SET version = 2 WHERE id = 1')
  }
}
