// 直接运行实际数据层和页面控制方法，系统服务与 ArkUI 组件使用本地替身。
const { DatabaseSync } = require('node:sqlite')
const ts = require('typescript')
const fs = require('node:fs')
const assert = require('node:assert/strict')
process.chdir(__dirname + '/../apps/harmonyos/entry/src/main/ets')
const sql = new DatabaseSync(':memory:')
let failure = ''
const db = {
  getStore() {
    return db
  },
  async executeSql(query, args = []) {
    if (failure && query.includes(failure)) throw Error('disk full')
    sql.prepare(query).run(...args)
  },
  async querySql(query, args = []) {
    let i = -1
    const rows = sql
      .prepare(query)
      .all(...args)
      .map((row) => Object.values(row))
    return {
      goToFirstRow: () => {
        i = 0
        return rows.length > 0
      },
      goToNextRow: () => ++i < rows.length,
      getString: (k) => rows[i][k],
      getLong: (k) => rows[i][k],
      getDouble: (k) => rows[i][k],
      close() {},
    }
  },
  async insert(table, values) {
    await db.executeSql(
      'INSERT OR REPLACE INTO ' +
        table +
        '(' +
        Object.keys(values).join(',') +
        ') VALUES (' +
        Object.keys(values)
          .map(() => '?')
          .join(',') +
        ')',
      Object.values(values),
    )
  },
  async createTransaction() {
    sql.exec('BEGIN')
    return {
      querySql: db.querySql,
      execute: db.executeSql,
      commit: () => sql.exec('COMMIT'),
      rollback: () => sql.exec('ROLLBACK'),
    }
  },
}
function read(path) {
  return fs
    .readFileSync(path + '.ets', 'utf8')
    .replace(/^import .*$/gm, '')
    .replace(/^export (default )?/gm, '')
}
const page =
  read('pages/DiaryPage')
    .split('  @Builder')[0]
    .replace('@Entry\n@Component\nstruct', 'class')
    .replace(/@(State|StorageProp\([^)]*\)) /g, '') + '}'
const source =
  [
    'model/Diary',
    'model/Tasks',
    'model/DiaryFormat',
    'database/DiarySchema',
    'database/DiaryStore',
    'database/DiaryHistory',
    '../../test/DiaryPlan.test',
  ]
    .map(read)
    .join('\n') +
  '\n' +
  page +
  '\nreturn {DiaryPage,DiaryHistory,migrateDiary,dayKey,previousDay,diaryPlanTest}'
const output = ts.transpileModule(source, {
  reportDiagnostics: true,
  compilerOptions: { target: ts.ScriptTarget.ES2022 },
})
assert.deepEqual(output.diagnostics, [])
class Stub {
  scrollTo() {}
}
const { DiaryPage, DiaryHistory, migrateDiary, dayKey, previousDay, diaryPlanTest } = new Function(
  'DatabaseHelper',
  'relationalStore',
  'Scroller',
  'DiaryPalette',
  'InsightsController',
  'describe',
  'it',
  'expect',
  output.outputText,
)(
  { getInstance: () => db },
  { ConflictResolution: {} },
  Stub,
  Stub,
  Stub,
  (n, f) => f(),
  (n, rank, f) => f(),
  (a) => ({
    assertEqual: (b) => assert.equal(a, b),
    assertTrue: () => assert.equal(a, true),
    assertFalse: () => assert.equal(a, false),
  }),
)
;(async () => {
  diaryPlanTest()
  sql.exec(`CREATE TABLE notes(id INTEGER PRIMARY KEY);
 CREATE TABLE diary(day TEXT PRIMARY KEY,plan TEXT,action TEXT,review TEXT,improve TEXT,weather TEXT,score INTEGER DEFAULT 0);
 INSERT INTO diary VALUES ('2024-02-28','','','','调整','',96),('2024-02-29','','','','','',0);
 CREATE TABLE diary_images(name TEXT, part INTEGER, data BLOB);`)
  failure = 'CREATE TABLE IF NOT EXISTS diary_reviews'
  await assert.rejects(migrateDiary(db))
  assert.equal(sql.prepare('SELECT version FROM diary_schema').get().version, 1)
  failure = ''
  await migrateDiary(db)
  await migrateDiary(db)
  const page = new DiaryPage()
  page.armClock = page.autoBackup = page.configureSchedule = page.fetchWeather = () => {}
  const store = page.store,
    history = new DiaryHistory()
  const day = '2024-02-29'
  assert.equal((await store.read('2024-02-28')).scored, true)
  await page.selectDay(day)
  assert.equal(page.entry.fields[0], '调整')
  assert.equal(page.entry.scored, false)
  page.changeScore(0)
  page.change(4, '随笔')
  assert.equal(await page.flush(), true)
  assert.equal((await store.read(day)).scored, true)
  const entry = await store.read(day)
  entry.photos = ['4_keep', '4_delete']
  await store.save(entry)
  sql.exec("INSERT INTO diary_images(name) VALUES ('4_keep'),('4_delete')")
  failure = 'UPDATE diary SET plan'
  await assert.rejects(history.remove(day))
  assert.equal((await history.list('', true)).length, 0)
  assert.deepEqual((await store.read(day)).photos, entry.photos)
  failure = ''
  await history.remove(day)
  assert.equal((await store.read(day)).hasContent(), false)
  const [item] = await history.list('', true)
  failure = 'INSERT OR REPLACE INTO diary (day'
  await assert.rejects(history.restore(item))
  assert.equal((await history.list('', true)).length, 1)
  failure = ''
  await history.restore(item)
  assert.equal((await history.list('', true)).length, 0)
  assert.deepEqual((await store.read(day)).photos, entry.photos)
  assert.equal((await store.read(day)).fields[4], '随笔')
  await page.selectDay(day)
  await page.removePhoto('4_delete')
  await history.purge()
  assert.equal(sql.prepare('SELECT COUNT(*) AS n FROM diary_images').get().n, 2)
  sql.exec('UPDATE diary_history SET recorded=1')
  await history.purge()
  assert.equal(sql.prepare('SELECT name FROM diary_images').get().name, '4_keep')
  assert.equal(sql.prepare('SELECT COUNT(*) AS n FROM diary_images').get().n, 1)
  await assert.rejects(history.restore(item))
  console.log('迁移中断重试、清单、主动零分、历史恢复回滚和图片引用清理通过')
  const today = dayKey(new Date()),
    yesterday = previousDay(today)
  await page.refreshDay()
  assert.equal(page.entry.day, day)
  await page.selectDay(yesterday)
  page.following = true
  page.privateOpen = true
  await page.refreshDay()
  assert.equal(page.entry.day, yesterday)
  assert.equal(page.pending, true)
  page.privateOpen = false
  await page.followDate(today)
  assert.equal(page.entry.day, today)
  await page.selectDay(yesterday)
  page.following = true
  page.focused = true
  page.change(3, '明日任务')
  await page.refreshDay()
  assert.equal(page.entry.day, yesterday)
  failure = 'INSERT OR REPLACE INTO diary('
  await page.selectDay(today)
  assert.equal(page.entry.day, yesterday)
  failure = ''
  await page.selectDay(today)
  assert.equal(page.entry.fields[0], '明日任务')
  console.log('补写日期、跨日隐私锁、输入保护、失败重试与计划继承通过')
})().catch((error) => {
  console.error(error)
  process.exit(1)
})
