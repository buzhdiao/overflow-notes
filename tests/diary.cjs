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
      isColumnNull: (k) => rows[i][k] === null,
      getBlob: (k) => rows[i][k],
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
    .replace(/@(State|Watch\([^)]*\)|StorageProp\([^)]*\)) /g, '') + '}'
const source =
  [
    'model/Diary',
    'model/Tasks',
    'model/Cards',
    'model/DiaryPrompts',
    'database/DeferredPlan',
    'database/MediaStore',
    'model/DiaryFormat',
    'database/DiarySchema',
    'database/DiaryStore',
    'database/DiaryHistory',
    'services/DiarySaveService',
    '../../test/DiaryPlan.test',
  ]
    .map(read)
    .join('\n') +
  '\n' +
  page +
  '\nreturn {DiaryPage,DiaryHistory,DiarySaveService,validCards,validCardLibrary,remapCardPhotos,DailyWeather,MediaStore,loadPrompts,savePrompts,migrateDiary,dayKey,previousDay,diaryPlanTest}'
const output = ts.transpileModule(source, {
  reportDiagnostics: true,
  compilerOptions: { target: ts.ScriptTarget.ES2022 },
})
assert.deepEqual(output.diagnostics, [])
class Stub {
  scrollTo() {}
}
const {
  DiaryPage,
  DiaryHistory,
  DiarySaveService,
  validCards,
  validCardLibrary,
  remapCardPhotos,
  DailyWeather,
  MediaStore,
  loadPrompts,
  savePrompts,
  migrateDiary,
  dayKey,
  previousDay,
  diaryPlanTest,
} = new Function(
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
  global.queueBackup = () => {}
  diaryPlanTest()
  sql.exec(`CREATE TABLE notes(id INTEGER PRIMARY KEY);
 CREATE TABLE diary(day TEXT PRIMARY KEY,plan TEXT,action TEXT,review TEXT,improve TEXT,weather TEXT,score INTEGER DEFAULT 0);
 INSERT INTO diary VALUES ('2024-02-28','','','','调整','',96),('2024-02-29','','','','','',0);
 CREATE TABLE diary_images(name TEXT, part INTEGER, data BLOB);`)
  failure = 'CREATE TABLE IF NOT EXISTS diary_reviews'
  await assert.rejects(migrateDiary(db))
  assert.equal(sql.prepare('SELECT version FROM diary_schema').get().version, 1)
  failure = 'CREATE TABLE diary_thumbnails'
  await assert.rejects(migrateDiary(db))
  assert.equal(sql.prepare('SELECT version FROM diary_schema').get().version, 2)
  assert.equal(sql.prepare("SELECT * FROM pragma_table_info('diary') WHERE name='mood'").get(), undefined)
  sql.exec(`INSERT INTO daily_weather VALUES ('2024-02-27',1708992000000,NULL,NULL,'旧地点','晴','手动');
    INSERT INTO diary(day,plan,action,review,improve,weather,manual_plan) VALUES
    ('2024-02-25','','','','','',1),('2024-02-26','','','','','',1);
    INSERT INTO diary_history (day,recorded,removed) VALUES ('2024-02-25',1,1);`)
  failure = 'CREATE INDEX incoming_source'
  await assert.rejects(migrateDiary(db))
  assert.equal(sql.prepare('SELECT version FROM diary_schema').get().version, 3)
  assert.equal(sql.prepare("SELECT 1 FROM sqlite_master WHERE name='diary_incoming'").get(), undefined)
  failure = 'ALTER TABLE diary_history ADD COLUMN lessons'
  await assert.rejects(migrateDiary(db))
  assert.equal(sql.prepare('SELECT version FROM diary_schema').get().version, 4)
  failure = 'ALTER TABLE diary_history ADD COLUMN card_text'
  await assert.rejects(migrateDiary(db))
  assert.equal(sql.prepare('SELECT version FROM diary_schema').get().version, 5)
  assert.equal(sql.prepare("SELECT 1 FROM pragma_table_info('diary') WHERE name='cards'").get(), undefined)
  failure = ''
  await migrateDiary(db)
  await migrateDiary(db)
  assert.equal(sql.prepare('SELECT version FROM diary_schema').get().version, 6)
  const home = new DiaryPage()
  home.ready = true
  home.refreshDay = home.insightsController.flush = () => {}
  let books = 0
  global.router = { pushUrl: async ({ url }) => {
    assert.equal(url, 'pages/NotebookPage')
    books++
  } }
  global.AppLock = { touch() {}, lock() {
    home.appUnlocked = false
    home.gateChanged()
    home.resetDestination()
  } }
  assert.equal(home.onBackPress(), false)
  home.destination = 'books'
  assert.equal(home.onBackPress(), true)
  assert.equal(home.destination, '')
  assert.equal(books, 0)
  for (const target of ['diary', 'calendar', 'review', 'books']) {
    assert.equal(home.appUnlocked, false)
    home.destination = target
    home.appUnlocked = true
    home.gateChanged()
    assert.equal(home.destination, '')
    assert.equal(home.tab, ['calendar', 'review'].includes(target) ? target : '')
    assert.equal(books, target === 'books' ? 1 : 0)
    await home.navigate('home')
    assert.equal(home.tab, '')
    assert.equal(home.appUnlocked, false)
  }
  const page = new DiaryPage()
  page.appUnlocked = true
  page.armClock = page.autoBackup = page.configureSchedule = page.fetchWeather = () => {}
  const store = page.store,
    history = new DiaryHistory()
  assert.equal((await store.read('2024-02-28')).cards, '')
  assert.equal(await store.loadCardLibrary(), '')
  const template = {
    id: 'trial-day',
    name: '锻炼',
    version: 1,
    items: [
      { id: '4', kind: 'text', title: '随笔' },
      { id: 'c-steps', kind: 'number', title: '步数', stats: true },
      { id: 'c-comment', kind: 'text', title: '感想', hidden: true },
    ],
  }
  const sample = {
    v: 1,
    template,
    values: [
      { id: 'c-steps', text: '0' },
      { id: 'c-comment', text: '很开心' },
    ],
  }
  const library = {
    v: 1,
    templates: [template],
    defaultId: 'trial-day',
    weekday: '',
    weekend: '',
    monthEnd: '',
    dates: [{ day: '2024-02-29', id: 'trial-day' }],
  }
  assert(validCardLibrary(JSON.stringify(library)))
  assert(!validCardLibrary(JSON.stringify({ ...library, values: [] })))
  assert(!validCardLibrary(JSON.stringify({ ...library, templates: [{ ...template, values: [] }] })))
  assert(!validCardLibrary(JSON.stringify({ ...library, weekday: 'missing' })))
  assert(
    !validCardLibrary(JSON.stringify({ ...library, dates: [{ day: '2023-02-29', id: 'trial-day' }] })),
  )
  const largeLibrary = structuredClone(library)
  largeLibrary.templates[0].items[0].hint = '🌟'.repeat(50000)
  await store.saveCardLibrary(JSON.stringify(largeLibrary))
  assert.equal(await store.loadCardLibrary(), JSON.stringify(largeLibrary))
  failure = 'INSERT INTO diary_card_library'
  await assert.rejects(store.saveCardLibrary(JSON.stringify(library)))
  failure = ''
  assert.equal(await store.loadCardLibrary(), JSON.stringify(largeLibrary))
  await store.saveCardLibrary(JSON.stringify(library))
  await assert.rejects(store.saveCardLibrary(JSON.stringify(sample)))
  assert.equal(await store.loadCardLibrary(), JSON.stringify(library))
  const serialized = JSON.stringify(sample)
  assert(validCards(serialized))
  const photoSample = structuredClone(sample)
  photoSample.template.items.push({ id: 'c-album', title: '相册', kind: 'photo' })
  photoSample.attachments = [{ index: 1, id: 'c-album' }]
  const bound = JSON.stringify(photoSample)
  assert(validCards(bound, ['0_plan', '4_picture']))
  assert(!validCards(bound, ['4_picture']))
  assert(!validCards(bound, ['4_picture', '1_action']))
  for (const index of [1.5, -1, '0']) {
    assert(!validCards(JSON.stringify({ ...photoSample, attachments: [{ index, id: 'c-album' }] })))
  }
  assert(!validCards(bound.replace('"c-album"}]', '"4"}]')))
  assert(
    !validCards(
      JSON.stringify({
        ...photoSample,
        attachments: photoSample.attachments.concat(photoSample.attachments),
      }),
    ),
  )
  assert.deepEqual(JSON.parse(remapCardPhotos(bound, [1, 0])).attachments, [{ index: 0, id: 'c-album' }])
  assert.deepEqual(JSON.parse(remapCardPhotos(bound, [0])).attachments, [])
  assert(validCards(serialized.replace('"0"', '"-0.25"')))
  assert(validCards(serialized.replace('"0"', '""')))
  for (const bad of [
    ' ',
    null,
    '[]',
    '{}',
    serialized.replace('"0"', '"1e6"'),
    serialized.replace('"number"', '"habit"').replace('"0"', '"2"'),
    serialized.replace('"number"', '"rating"').replace('"0"', '"100.1"'),
    serialized.replace('"number"', '"progress"').replace('"0"', '"-1"'),
    serialized.replace('"text"', '"rating"'),
    serialized.replace('"trial-day"', '"非 ASCII"'),
    serialized.replace('"很开心"', JSON.stringify('🌟'.repeat(131072))),
    JSON.stringify({ ...sample, values: [...sample.values, sample.values[0]] }),
    JSON.stringify({ ...sample, values: [{ id: '4', text: '内置值' }] }),
    JSON.stringify({ ...sample, values: [{ id: 'c-missing', text: '孤立值' }] }),
    JSON.stringify({
      ...sample,
      template: { ...template, items: [...template.items, template.items[1]] },
    }),
    JSON.stringify({
      ...sample,
      template: {
        ...template,
        items: Array.from({ length: 65 }, (_, i) => ({ id: 'c-' + i, title: '卡', kind: 'text' })),
      },
    }),
  ])
    assert.equal(validCards(bad), false)
  const cardDay = '2024-01-02'
  const cardsOnly = await store.read(cardDay)
  const writeQueue = new DiarySaveService(store)
  cardsOnly.cards = '{}'
  writeQueue.changed()
  assert.equal(await writeQueue.flush(cardsOnly, () => {}), false)
  await assert.rejects(store.save(cardsOnly))
  assert.equal((await store.read(cardDay)).cards, '')
  cardsOnly.cards = serialized
  assert(cardsOnly.hasContent())
  assert(await writeQueue.flush(cardsOnly, () => {}))
  const indexText = () => sql.prepare('SELECT card_text FROM diary WHERE day=?').get(cardDay).card_text
  assert.equal(indexText(), '0\n很开心')
  await history.snapshot(cardDay)
  cardsOnly.cards = serialized.replace('很开心', '今天累了')
  await store.save(cardsOnly)
  const [firstVersion] = await history.list(cardDay, false)
  assert(firstVersion.snippet.includes('很开心'))
  assert(
    (await history.compare(firstVersion)).some(
      (change) => change.current.includes('今天累了') && change.previous.includes('很开心'),
    ),
  )
  sql.prepare("UPDATE diary_history SET cards='{}' WHERE id=?").run(firstVersion.id)
  await assert.rejects(history.restore(firstVersion))
  assert.equal(indexText(), '0\n今天累了')
  sql.prepare("UPDATE diary_history SET cards=?,card_text='' WHERE id=?").run(serialized, firstVersion.id)
  await history.restore(firstVersion)
  assert.equal(indexText(), '0\n很开心')
  assert.equal((await store.read(cardDay)).cards, serialized)
  await history.remove(cardDay)
  assert.equal((await store.read(cardDay)).cards, '')
  assert.equal(indexText(), '')
  const [removedVersion] = await history.list('', true)
  await history.restore(removedVersion)
  assert.equal((await store.read(cardDay)).cards, serialized)
  assert.equal(indexText(), '0\n很开心')
  await store.saveCardLibrary('')
  sql.prepare('DELETE FROM diary WHERE day=?').run(cardDay)
  sql.prepare('DELETE FROM diary_history WHERE day=?').run(cardDay)
  console.log('卡片校验、模板库、保存重试、历史版本与回收站恢复通过')
  assert.equal((await store.read('2024-02-25')).removed, true)
  assert.equal((await store.read('2024-02-26')).removed, false)
  assert.equal((await store.observation('2024-02-27')).status, 'legacy')
  const weather = new DailyWeather(new Date('2024-02-26T01:00:00Z'), 20, 110)
  weather.day = '2024-02-26'
  weather.offsetMinutes = 480
  weather.source = '手动'
  weather.summary = '中雨'
  weather.temperature = 0
  await store.saveManual(weather)
  const readBack = await store.observation(weather.day)
  assert.equal(readBack.localClock(), '09:00')
  assert.equal(readBack.temperature, 0)
  assert.equal(readBack.zone(), 'UTC+08:00')
  weather.source = '系统'
  weather.summary = '晴'
  await store.record(weather)
  assert.equal((await store.observation(weather.day)).summary, '中雨')
  const prompts = await loadPrompts()
  prompts[4] = '日常模板'
  await savePrompts(prompts)
  assert.equal((await loadPrompts())[4], '日常模板')
  failure = 'INSERT INTO diary_prompts'
  await assert.rejects(savePrompts(['新', '', '', '', '']))
  failure = ''
  assert.equal((await loadPrompts())[4], '日常模板')
  console.log('版本 3 回滚、旧空计划、时区与模板通过')
  const day = '2024-02-29'
  assert.equal((await store.read('2024-02-28')).scored, true)
  await page.selectDay(day)
  assert.equal(page.entry.fields[0], '调整')
  assert.equal(page.entry.scored, false)
  page.changeScore(0)
  page.change(4, '随笔')
  page.change(5, '及时沟通')
  page.change(6, '准备不足')
  page.change(7, '提前检查')
  assert.equal(await page.flush(), true)
  assert.equal((await store.read(day)).scored, true)
  const entry = await store.read(day)
  entry.mood = '😊 开心'
  entry.tags = ['生活', '读书']
  entry.favorite = true
  entry.photos = ['4_delete', '4_keep']
  entry.cards = bound
  await store.save(entry)
  sql.exec("INSERT INTO diary_images VALUES ('4_keep',0,x'01'),('4_delete',0,x'02'),('orphan',0,x'03')")
  const media = new MediaStore()
  assert.equal((await media.usage()).orphanCount, 1)
  assert.equal((await media.days(''))[0].day, day)
  await media.cache('4_keep', new Uint8Array([1, 2, 3]).buffer)
  assert.equal((await media.cached('4_keep')).byteLength, 3)
  await media.cache('4_keep', new ArrayBuffer(131073))
  assert.equal((await media.cached('4_keep')).byteLength, 3)
  for (let i = 0; i < 260; i++) {
    const name = 'preview-' + i
    sql.prepare("INSERT INTO diary_images VALUES (?,0,x'01')").run(name)
    await media.cache(name, new ArrayBuffer(128))
  }
  assert.equal(sql.prepare('SELECT COUNT(*) AS n FROM diary_thumbnails').get().n, 256)
  await media.clearCache()
  assert.equal(await media.cached('4_keep'), null)
  await media.removeOrphans()
  assert.equal(await media.check(), true)
  sql.exec("INSERT INTO diary_images VALUES ('4_keep',2,x'01')")
  assert.equal(await media.check(), false)
  sql.exec("UPDATE diary_images SET part=1 WHERE part=2")
  assert.equal(await media.check(), false)
  sql.exec("UPDATE diary_images SET data=zeroblob(196608) WHERE name='4_keep' AND part=0")
  assert.equal(await media.check(), true)
  sql.exec('DELETE FROM diary_images WHERE part=1')
  assert.equal(await media.check(), true)
  failure = 'UPDATE diary SET plan'
  await assert.rejects(history.remove(day))
  assert.equal((await history.list('', true)).length, 0)
  assert.deepEqual((await store.read(day)).photos, entry.photos)
  failure = ''
  await history.remove(day)
  assert.equal((await store.read(day)).hasContent(), false)
  assert.equal((await store.read(day)).removed, true)
  const [item] = await history.list('', true)
  assert.ok((await history.compare(item)).some((change) => change.previous === '生活、读书'))
  await media.removeOrphans()
  assert.equal((await media.usage()).photos, 2)
  failure = 'INSERT OR REPLACE INTO diary (day'
  await assert.rejects(history.restore(item))
  assert.equal((await history.list('', true)).length, 1)
  failure = ''
  await history.restore(item)
  assert.deepEqual((await store.read(day)).fields.slice(5), ['及时沟通', '准备不足', '提前检查'])
  assert.equal((await history.list('', true)).length, 0)
  assert.deepEqual((await store.read(day)).photos, entry.photos)
  assert.equal((await store.read(day)).removed, false)
  assert.equal((await store.read(day)).favorite, true)
  assert.equal((await store.read(day)).mood, '😊 开心')
  assert.equal((await store.read(day)).fields[4], '随笔')
  await page.selectDay(day)
  assert.equal((await store.read(day)).cards,bound)
  await page.removePhoto('4_delete')
  assert.deepEqual(JSON.parse((await store.read(day)).cards).attachments,[{index:0,id:'c-album'}])
  await history.purge()
  assert.equal(sql.prepare('SELECT COUNT(*) AS n FROM diary_images').get().n, 2)
  sql.exec('UPDATE diary_history SET recorded=1')
  await history.purge()
  assert.equal(sql.prepare('SELECT name FROM diary_images').get().name, '4_keep')
  assert.equal(sql.prepare('SELECT COUNT(*) AS n FROM diary_images').get().n, 1)
  await assert.rejects(history.restore(item))
  console.log('迁移中断重试、清单、主动零分、历史恢复回滚和图片引用清理通过')
  const save = store.save.bind(store)
  let resume
  store.save = async (row) => {
    await save(row)
    await new Promise((resolve) => {
      resume = resolve
    })
  }
  page.change(4, '第一段')
  const writing = page.flush()
  await new Promise((resolve) => setImmediate(resolve))
  store.save = save
  page.change(4, '第二段')
  resume()
  assert(await writing)
  assert.equal((await store.read(day)).fields[4], '第二段')
  await page.flush()
  page.privateOpen = true
  page.appUnlocked = false
  page.gateChanged()
  assert.equal(page.privateOpen, false)
  page.appUnlocked = true
  const inheritedDay = '2024-03-21'
  await store.ensureDay('2024-03-20')
  await store.ensureDay(inheritedDay)
  sql.exec("UPDATE diary SET improve='只有继承计划' WHERE day='2024-03-20'")
  await history.remove(inheritedDay)
  await history.remove(inheritedDay)
  const bin = (await history.list('', true)).filter(item => item.day === inheritedDay)
  assert.equal(bin.length, 1)
  assert.equal((await history.list(inheritedDay, false)).length, 0)
  assert((await history.compare(bin[0])).some(item => item.previous.includes('只有继承计划')))
  await history.restore(bin[0])
  assert.equal((await store.read(inheritedDay)).manualPlan, false)
  assert.equal((await store.read(inheritedDay)).fields[0], '只有继承计划')
  sql.exec("UPDATE diary SET improve='修改后的改进' WHERE day='2024-03-20'")
  assert.equal((await store.read(inheritedDay)).fields[0], '修改后的改进')
  sql.exec("UPDATE diary SET manual_plan=1, improve='', plan='- [>] 延期项目 〔延期至 2024-03-21〕' WHERE day='2024-03-20'")
  await history.remove(inheritedDay)
  const [deferredOnly] = await history.list('', true)
  assert.equal(deferredOnly.day, inheritedDay)
  await history.restore(deferredOnly)
  assert.equal((await store.read(inheritedDay)).fields[0], '- [ ] 延期项目')
  const targetDay = '2024-03-05'
  await store.ensureDay(targetDay)
  sql.exec("UPDATE diary SET plan_snapshot='旧计划',weather='晴' WHERE day='2024-03-05'")
  await history.snapshot(targetDay)
  const [past] = await history.list(targetDay, false)
  sql.exec("UPDATE diary SET weather='雨',plan_snapshot='' WHERE day='2024-03-05'")
  const changes = await history.compare(past)
  assert(changes.some(part => part.previous === '晴' && part.current === '雨'))
  assert(changes.some(part => part.previous.includes('旧计划')))
  await store.ensureDay('2024-03-04')
  sql.exec("UPDATE diary SET improve='新计划' WHERE day='2024-03-04'")
  await history.restore(past)
  assert.equal((await store.read(targetDay)).fields[0], '新计划')
  await history.remove('2024-03-04')
  await history.restore(past)
  assert.equal((await store.read(targetDay)).fields[0], '')
  assert.equal((await store.read(targetDay)).weather, '晴')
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
  assert.equal(page.dailyPending, true)
  const refresh = page.refreshDay.bind(page)
  let resumed = 0
  page.refreshDay = () => { resumed++ }
  page.tab = 'stats'
  page.resumeDaily()
  assert.equal(resumed, 0)
  page.tab = ''
  page.resumeDaily()
  page.resumeDaily()
  assert.equal(resumed, 1)
  page.refreshDay = refresh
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
