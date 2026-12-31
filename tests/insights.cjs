process.chdir(__dirname + '/../apps/harmonyos/entry/src/main/ets')
const { DatabaseSync } = require('node:sqlite'),
  ts = require('typescript'),
  fs = require('fs'),
  assert = require('node:assert/strict')
const sql = new DatabaseSync(':memory:')
const db = {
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
  'model/Insights',
  'database/DiarySchema',
  'database/InsightsStore',
  '../../test/Insights.test',
]
  .map(read)
  .join('\n')
source += '\nreturn {migrateDiary,InsightsStore,SearchFilter,insightsTest}'
let output = ts.transpileModule(source, {
  reportDiagnostics: true,
  compilerOptions: { target: ts.ScriptTarget.ES2022 },
})
assert.deepEqual(output.diagnostics, [])
const { migrateDiary, InsightsStore, SearchFilter, insightsTest } = new Function(
  'describe',
  'it',
  'expect',
  output.outputText,
)(
  (n, f) => f(),
  (n, rank, f) => {
    f()
    console.log(n, 'OK')
  },
  (a) => ({ assertEqual: (b) => assert.equal(a, b), assertTrue: () => assert.equal(a, true) }),
)
;(async () => {
  insightsTest()
  sql.exec(`CREATE TABLE notes(title TEXT,content TEXT,book_id TEXT,note_uuid TEXT,updated_at INTEGER);
 CREATE TABLE notebooks(id TEXT,name TEXT,salt TEXT,proof TEXT);
 INSERT INTO notebooks VALUES ('default','一般','',''),('locked','上锁','s','p'),('broken','异常','','p');
 CREATE TABLE diary(day TEXT PRIMARY KEY,plan TEXT,action TEXT,review TEXT,improve TEXT,weather TEXT,score INTEGER DEFAULT 0);
 INSERT INTO diary VALUES ('2024-02-26','','','','','晴',0),('2024-02-27','','','','调整','',96),('2024-02-28','','','','','',0),('2024-02-29','','','','','',0);`)
  await migrateDiary(db)
  await migrateDiary(db)
  const store = new InsightsStore(db)
  sql.exec(`UPDATE diary SET is_scored=1,photos='["4_aa.png"]',journal='测试% A' WHERE day='2024-02-29';
 INSERT INTO daily_weather VALUES ('2024-02-29',0,NULL,NULL,'南京','晴','手动');`)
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
  console.log('SQL review inheritance and manual clear OK', process.env.TZ)
})().catch((error) => {
  console.error(error)
  process.exit(1)
})
