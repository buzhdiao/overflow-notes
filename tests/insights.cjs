process.chdir(__dirname + '/../apps/harmonyos/entry/src/main/ets')
const { DatabaseSync } = require('node:sqlite'),
  ts = require('typescript'),
  fs = require('fs'),
  assert = require('node:assert/strict')
const sql = new DatabaseSync(':memory:')
const db = {
  createTransaction: async () => {
    sql.exec('BEGIN')
    return {
      execute: async (query, args = []) => sql.prepare(query).run(...args),
      querySql: db.querySql,
      commit: () => sql.exec('COMMIT'),
      rollback: () => sql.exec('ROLLBACK'),
    }
  },
  executeSql: async (query, args = []) => sql.prepare(query).run(...args),
  querySql: async (query, args = []) => {
    let i = -1,
      rows = sql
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
      close() {},
    }
  },
}
function read(path) {
  return fs
    .readFileSync(path + '.ets', 'utf8')
    .replace(/^import .*$/gm, '')
    .replace(/^export (default )?/gm, '')
}
let source = [
  'model/Diary',
  'model/Tasks',
  'model/Insights',
  'database/DiarySchema',
  'database/DeferredPlan',
  'database/InsightsStore',
  '../../test/Insights.test',
]
  .map(read)
  .join('\n')
source +=
  '\nreturn {migrateDiary,InsightsStore,SearchFilter,insightsTest, Summary, deferredPlan, tasks, changeTask, TaskStats, carryTasks, goalChoices, diaryWords}'
let output = ts.transpileModule(source, {
  reportDiagnostics: true,
  compilerOptions: { target: ts.ScriptTarget.ES2022 },
})
assert.deepEqual(output.diagnostics, [])
const {
  migrateDiary,
  InsightsStore,
  SearchFilter,
  insightsTest,
  Summary,
  deferredPlan,
  tasks,
  changeTask,
  TaskStats,
  carryTasks,
  goalChoices,
  diaryWords,
} = new Function('describe', 'it', 'expect', output.outputText)(
  (n, f) => f(),
  (n, rank, f) => {
    f()
    console.log(n, 'OK')
  },
  (a) => ({ assertEqual: (b) => assert.equal(a, b), assertTrue: () => assert.equal(a, true) }),
)
;(async () => {
  insightsTest()
  assert.equal(diaryWords([' 晨跑 ', 'a\nb', '🚲']), 5)
  const original = '说明\n- [ ] 散步\n- [X] 阅读\n- [ ] 旅行\n- [ ] 写信'
  const moved = changeTask(original, tasks(original)[0], '>', '2024-03-01')
  const cancelled = changeTask(moved, tasks(moved)[2], '-', '有雨')
  assert.equal(tasks(cancelled)[2].reason, '有雨')
  assert.equal(changeTask(original, tasks(original)[2], '-', '  '), original)
  assert.deepEqual(
    goalChoices(cancelled).map((row) => row.text),
    ['说明', '写信'],
  )
  assert.equal(changeTask(cancelled, tasks(cancelled)[2], ' '), moved)
  assert.equal(changeTask(moved, tasks(moved)[0], ' '), original)
  const stats = new TaskStats(cancelled)
  assert.equal(stats.rate(), '25%')
  assert.deepEqual([stats.done, stats.pending, stats.deferred, stats.dropped], [1, 1, 1, 1])
  assert.equal(carryTasks(cancelled, '原文'), '原文\n- [ ] 写信')
  assert.equal(carryTasks(cancelled, '- [ ] 写信'), '- [ ] 写信')
  assert.equal(changeTask(cancelled, tasks(original)[0], '>', '2024-03-03'), cancelled)
  sql.exec(`CREATE TABLE notes(title TEXT,content TEXT,book_id TEXT,note_uuid TEXT,updated_at INTEGER);
 CREATE TABLE notebooks(id TEXT,name TEXT,salt TEXT,proof TEXT);
 INSERT INTO notebooks VALUES ('default','一般','',''),('locked','上锁','s','p'),('broken','异常','','p');
 CREATE TABLE diary(day TEXT PRIMARY KEY,plan TEXT,action TEXT,review TEXT,improve TEXT,weather TEXT,score INTEGER DEFAULT 0);
 INSERT INTO diary VALUES ('2024-02-26','','','','','晴',0),('2024-02-27','','','','调整','',96),('2024-02-28','','','','','',0),('2024-02-29','','','','','',0);`)
  await migrateDiary(db)
  await migrateDiary(db)
  const store = new InsightsStore(db)
  sql.exec(`UPDATE diary SET is_scored=1,photos='["4_aa.png"]',journal='测试% A' WHERE day='2024-02-29';
 INSERT INTO daily_weather(day,captured,latitude,longitude,place,summary,source) VALUES ('2024-02-29',0,NULL,NULL,'南京','晴','手动');`)
  for (let [id, book, deleted] of [
    ['n1', 'default', 0],
    ['n2', 'locked', 0],
    ['n3', 'broken', 0],
    ['n4', 'default', 1],
  ])
    sql
      .prepare('INSERT INTO notes VALUES(?,?,?,?,?,?,?,?)')
      .run('测试', '普通内容', book, id, new Date(2024, 1, 29, 12).getTime(), 'note', '', deleted)
  const rows = await store.summaries('2024-03-01')
  assert.deepEqual(
    rows.map((r) => [r.day, r.scored, r.score]),
    [
      ['2024-02-29', true, 0],
      ['2024-02-27', true, 96],
    ],
  )
  const search = (fields = {}, offset = 0) => store.search(Object.assign(new SearchFilter(), fields), offset)
  assert.deepEqual(
    (await search({ term: '测试' })).map((r) => r.noteId),
    ['', 'n1'],
  )
  assert.deepEqual(
    (await search({ term: '测试' }, 1)).map((r) => r.noteId),
    ['n1'],
  )
  sql.exec("UPDATE diary SET lessons='提前检查' WHERE day='2024-02-29'")
  assert.equal((await search({ term: '提前检查' }))[0].day, '2024-02-29')
  assert.equal((await search({ section: 7, term: '提前检查' })).length, 1)
  assert.equal((await search({ section: 6, term: '提前检查' })).length, 0)
  sql.exec("UPDATE diary SET lessons=''")
  assert.equal((await search({ term: '%' })).length, 1)
  assert.equal((await search({ term: "' OR 1=1 --" })).length, 0)
  assert.equal((await search({ term: '测试', section: 0 })).length, 0)
  assert.deepEqual(
    (await search({ section: 0, term: '调整' })).map((r) => r.day),
    ['2024-02-28'],
  )
  assert.deepEqual(
    (
      await search({
        term: 'a',
        section: 4,
        min: '0',
        max: '0',
        photos: true,
        weather: '晴',
        location: '南京',
      })
    ).map((r) => r.day),
    ['2024-02-29'],
  )
  assert.equal((await search({ min: '0', max: '0' })).length, 1)
  assert.equal((await search({ start: '2024-02-29', end: '2024-02-29' })).length, 2)
  console.log('SQL summary, ordinary search, privacy, filter, paging OK')
  sql
    .prepare('UPDATE diary SET plan=?, tags=?, mood=?, favorite=1 WHERE day=?')
    .run(cancelled, '["散步","读书笔记"]', '😊 开心', '2024-02-29')
  sql.exec("UPDATE diary SET removed=1, journal='已删除' WHERE day='2024-02-27'")
  assert.deepEqual(
    (await search({ tag: '散步', mood: '开心', favorite: true })).map((r) => r.day),
    ['2024-02-29'],
  )
  assert.equal((await search({ tag: '读书' })).length, 0)
  assert.equal((await search({ term: '已删除' })).length, 0)
  assert.equal((await search({ section: 0, term: '调整' })).length, 0)
  const target = await deferredPlan(db, '2024-03-01', '明天')
  assert.equal(tasks(target)[0].count, 1)
  sql.exec("INSERT INTO diary(day,plan,action,review,improve,weather) VALUES ('2024-03-01','','','','','')")
  const query = {section: 0, term: '散步', start: '2024-03-01', end: '2024-03-01'}
  assert((await search(query))[0].excerpt.includes('散步'))
  assert.equal((await search(query, 1)).length, 0)
  assert.equal((await search({...query, favorite: true})).length, 0)
  assert.equal((await search({...query, section: 4})).length, 0)
  assert.equal((await search({...query, section: -1}))[0].day, '2024-03-01')
  sql.exec("UPDATE diary SET manual_plan=1 WHERE day='2024-03-01'")
  assert.equal((await search(query)).length, 0)
  sql.exec("DELETE FROM diary WHERE day='2024-03-01'")
  const twice = changeTask(target, tasks(target)[0], '>', '2024-03-02')
  sql
    .prepare("INSERT INTO diary(day,plan,action,review,improve,weather) VALUES ('2024-03-01',?,'','','','')")
    .run(twice)
  assert.equal(tasks(await deferredPlan(db, '2024-03-02', ''))[0].count, 2)
  const history = await store.summaries('2024-03-01', '2024-02-29')
  const metrics = new Summary(history, '2024-02-29', '2024-03-01', '2024-03-01')
  assert.equal(metrics.tasks.deferred, 2)
  assert.equal(metrics.days, 2)
  assert.equal(metrics.words, diaryWords([cancelled, '测试% A', twice]))
  sql.exec("UPDATE diary SET removed=1 WHERE day='2024-03-01'")
  assert.equal(await deferredPlan(db, '2024-03-02', ''), '')
  console.log('defer, drop, carry, summary, tags and removed isolation OK')
  for (let kind of ['week', 'month', 'year']) {
    let entry = await store.review(kind, '2024-12-29')
    entry.edit(3, '散步')
    await store.save(entry)
    let next = await store.review(kind, '2025-01-01')
    assert.equal(next.fields[0], '散步')
    next.edit(1, '做了')
    await store.save(next)
    entry.edit(3, '散步2')
    await store.save(entry)
    next = await store.review(kind, '2025-01-01')
    assert.equal(next.fields[0], '散步2')
    next.edit(0, '')
    await store.save(next)
    next = await store.review(kind, '2025-01-01')
    assert.equal(next.fields[0], '')
    assert.equal(next.fields[1], '做了')
  }
  await Promise.all([
    store.saveDraft('day:2024-03-01', 'a'),
    store.saveDraft('day:2024-03-01', 'b'),
    store.saveDraft('day:2024-03-02', 'c'),
  ])
  assert.equal(await store.draft('day:2024-03-01'), 'b')
  assert.equal(await store.draft('day:2024-03-02'), 'c')
  await store.saveDraft('day:2024-03-01', '')
  assert.equal(await store.draft('day:2024-03-01'), '')
  const broken = new InsightsStore({
    ...db,
    executeSql: async () => {
      throw Error('disk full')
    },
  })
  assert.equal(await broken.saveDraft('day:2024-03-03', '临时'), false)
  assert.equal(await store.draft('day:2024-03-03'), '临时')
  assert.equal(await store.saveDraft('day:2024-03-03', '重试'), true)
  assert.equal(await store.draft('day:2024-03-03'), '重试')
  for (const [parent, child] of [
    ['year', 'month'],
    ['month', 'week'],
    ['week', 'day'],
  ]) {
    const item = await store.review(parent, '2024-03-04')
    item.edit(0, '- [ ] ' + parent)
    await store.save(item)
    assert.equal(await store.sourcePlan(child, '2024-03-04', false), '- [ ] ' + parent)
    item.load('', false, '- [ ] 阅读')
    item.edit(0, '- [x] 阅读')
    assert.match(item.followUp(), /已完成 1 项/)
  }
  sql.exec(`UPDATE diary SET removed=0, journal='跨年' WHERE day='2024-03-01';
    INSERT INTO diary(day,plan,action,review,improve,weather) VALUES ('2024-03-02','记录','','','','');`)
  const short = await store.summaries('2024-03-02', '2024-03-01')
  assert.equal(new Summary(short, '2024-03-01', '2024-03-02', '2024-03-02').streak, 3)
  assert.equal((await store.summaries('2028-02-29', '', true)).length, 1)
  sql.exec(`WITH RECURSIVE dates(day) AS (VALUES('1990-01-01')
    UNION ALL SELECT date(day,'+1 day') FROM dates WHERE day < '2019-12-31')
    INSERT INTO diary(day,plan,action,review,improve,weather)
    SELECT day,'','记录','','','' FROM dates`)
  const bounded = await store.summaries('2019-12-31', '2019-01-01')
  assert.equal(bounded.length, 365)
  assert.equal(new Summary(bounded, '2019-12-01', '2019-12-31', '2024-03-01').streak, 10957)
  console.log('day drafts, parent goals, 30-year boundary streak and anniversary OK')
  console.log('SQL review inheritance and manual clear OK', process.env.TZ)
})().catch((error) => {
  console.error(error)
  process.exit(1)
})
