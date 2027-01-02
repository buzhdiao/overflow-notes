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
  if (version > 6) throw new Error('Unsupported diary schema')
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
  if (version < 3) {
    const tx = await db.createTransaction()
    try {
      for (const table of ['diary', 'diary_history']) {
        await tx.execute("ALTER TABLE " + table + " ADD COLUMN plan_snapshot TEXT NOT NULL DEFAULT ''")
        await tx.execute("ALTER TABLE " + table + " ADD COLUMN mood TEXT NOT NULL DEFAULT ''")
        await tx.execute("ALTER TABLE " + table + " ADD COLUMN tags TEXT NOT NULL DEFAULT '[]'")
        await tx.execute('ALTER TABLE ' + table + ' ADD COLUMN favorite INTEGER NOT NULL DEFAULT 0')
      }
      await tx.execute('ALTER TABLE diary ADD COLUMN removed INTEGER NOT NULL DEFAULT 0')
      // 单日包可能缺少前一天。补写来源后不再使用快照，以后清空 A 也不会复活旧计划。
      for (const event of ['INSERT', 'UPDATE']) {
        await tx.execute('CREATE TRIGGER follow_source_' + event + ' AFTER ' + event + ' ON diary ' +
          "WHEN NEW.improve<>'' OR NEW.removed=1 BEGIN UPDATE diary SET plan_snapshot='' " +
          "WHERE day=date(NEW.day,'+1 day') AND plan_snapshot<>''; END")
      }
      // 仅将仍有删除凭据的旧空行识别为已删除，不能误清用户主动留空的计划。
      await tx.execute(`UPDATE diary SET removed=1 WHERE manual_plan=1 AND plan='' AND action='' AND
        review='' AND improve='' AND journal='' AND weather='' AND photos='[]' AND is_scored=0
        AND (SELECT h.removed FROM diary_history h WHERE h.day=diary.day ORDER BY h.id DESC LIMIT 1)=1`)
      await tx.execute('ALTER TABLE daily_weather ADD COLUMN offset_minutes INTEGER NOT NULL DEFAULT 0')
      await tx.execute('ALTER TABLE daily_weather ADD COLUMN observed INTEGER NOT NULL DEFAULT 0')
      await tx.execute('ALTER TABLE daily_weather ADD COLUMN temperature REAL')
      await tx.execute("ALTER TABLE daily_weather ADD COLUMN status TEXT NOT NULL DEFAULT 'legacy'")
      await tx.execute(`UPDATE daily_weather SET offset_minutes=COALESCE(
        CAST((strftime('%s',captured/1000,'unixepoch','localtime')-captured/1000)/60 AS INTEGER),0)`)
      await tx.execute("CREATE INDEX diary_delayed ON diary(day) WHERE removed=0 AND instr(plan,'〔延期至 ')>0")
      await tx.execute("CREATE TABLE diary_task_drafts (scope TEXT PRIMARY KEY, draft TEXT NOT NULL)")
      await tx.execute("CREATE TABLE diary_prompts (section INTEGER PRIMARY KEY, prompt TEXT NOT NULL)")
      await tx.execute('CREATE INDEX diary_favorite ON diary(favorite, day)')
      await tx.execute("CREATE INDEX diary_album ON diary(day) WHERE photos<>'[]' AND removed=0")
      await tx.execute('CREATE INDEX history_retention ON diary_history(recorded)')
      await tx.execute('CREATE TABLE diary_thumbnails (name TEXT PRIMARY KEY, data BLOB NOT NULL, used INTEGER NOT NULL)')
      await tx.execute('CREATE INDEX thumbnail_age ON diary_thumbnails(used)')
      await tx.execute('UPDATE diary_schema SET version=3 WHERE id=1')
      await tx.commit()
    } catch (_) {
      await tx.rollback()
      throw new Error('Diary schema upgrade failed')
    }
  }
  if (version < 4) {
    const tx = await db.createTransaction()
    try {
      // 来源已补写或删除时，历史版本也不能再把导入时的临时计划带回来。
      for (const table of ['diary', 'diary_history']) {
        await tx.execute("UPDATE " + table + " SET plan_snapshot='' WHERE plan_snapshot<>'' AND " +
          "date(day,'-1 day') IN (SELECT day FROM diary WHERE improve<>'' OR removed=1)")
      }
      for (const event of ['INSERT', 'UPDATE']) {
        await tx.execute('CREATE TRIGGER history_source_' + event + ' AFTER ' + event + ' ON diary ' +
          "WHEN NEW.improve<>'' OR NEW.removed=1 BEGIN UPDATE diary_history SET plan_snapshot='' " +
          "WHERE day=date(NEW.day,'+1 day') AND plan_snapshot<>''; END")
      }
      await tx.execute(`CREATE TABLE diary_incoming (source TEXT NOT NULL, target TEXT NOT NULL,
        task TEXT NOT NULL, PRIMARY KEY(target,source,task))`)
      await tx.execute('CREATE INDEX incoming_source ON diary_incoming(source)')
      for (const event of ['INSERT', 'UPDATE']) {
        await tx.execute('CREATE TRIGGER incoming_source_' + event + ' AFTER ' + event + ' ON diary ' +
          "WHEN NEW.manual_plan=1 OR NEW.plan<>'' OR NEW.removed=1 BEGIN " +
          "DELETE FROM diary_incoming WHERE source=NEW.day; END")
      }
      await tx.execute('UPDATE diary_schema SET version=4 WHERE id=1')
      await tx.commit()
    } catch (_) {
      await tx.rollback()
      throw new Error('Diary history migration failed')
    }
  }
  if (version < 5) {
    const tx = await db.createTransaction()
    try {
      for (const table of ['diary', 'diary_history']) {
        for (const column of ['positives', 'negatives', 'lessons']) {
          await tx.execute("ALTER TABLE " + table + " ADD COLUMN " + column + " TEXT NOT NULL DEFAULT ''")
        }
      }
      await tx.execute('UPDATE diary_schema SET version=5 WHERE id=1')
      await tx.commit()
    } catch (_) {
      await tx.rollback()
      throw new Error('Diary reflection migration failed')
    }
  }
  if (version < 6) {
    const tx = await db.createTransaction()
    try {
      for (const table of ['diary', 'diary_history']) {
        await tx.execute("ALTER TABLE " + table + " ADD COLUMN cards TEXT NOT NULL DEFAULT ''")
        await tx.execute("ALTER TABLE " + table + " ADD COLUMN card_text TEXT NOT NULL DEFAULT ''")
      }
      await tx.execute('CREATE TABLE diary_card_library (part INTEGER PRIMARY KEY, content TEXT NOT NULL)')
      await tx.execute('UPDATE diary_schema SET version=6 WHERE id=1')
      await tx.commit()
    } catch (_) {
      await tx.rollback()
      throw new Error('Diary cards migration failed')
    }
  }
}
