// 卡片测试仅依赖真实模型和页面控制逻辑。无需设备、应用数据库或账户。
const assert = require('node:assert/strict')
const fs = require('node:fs')
const ts = require('typescript')
const { DatabaseSync } = require('node:sqlite')
const root = __dirname + '/../apps/harmonyos/entry/src/main/ets/'
function read(name) {
  return fs
    .readFileSync(root + name + '.ets', 'utf8')
    .replace(/^import [\s\S]*? from .*$/gm, '')
    .replace(/^export /gm, '')
}
function logic(name) {
  return (
    read(name)
      .split('  @Builder')[0]
      .split('  build() {')[0]
      .replace(/@(Entry|Component)\n/g, '')
      .replace(/@(Prop|State|Watch\([^)]*\)|StorageProp\([^)]*\)) /g, '')
      .replace('struct ', 'class ') + '}'
  )
}
const source =
  ['model/Diary', 'model/Tasks', 'model/Cards', 'model/CardReport']
    .map(read)
    .concat(['pages/DiaryPage', 'components/CardManager', 'components/CardInsights'].map(logic))
    .join('\n') +
  '\nreturn {Diary,DiaryPage,CardManager,CardInsights,CardTemplate,CardItem,CardReport,CardRule,applyTemplate,' +
  'selectTemplate,saveTemplate,deleteTemplate,defaultCards,standardCards,addCardGroup,moveCard,' +
  'toggleCardDay,cardPhotos,validCards,attachPhotos,importTemplate,validCardLibrary,cardData,cardText,openCards,encodeCards,setCardText,checkTemplate}'
const output = ts.transpileModule(source, {
  reportDiagnostics: true,
  compilerOptions: { target: ts.ScriptTarget.ES2022 },
})
assert.deepEqual(output.diagnostics, [])
class Stub {
  scrollEdge() {}
  scrollTo() {}
  checkpoint() {}
  schedule() {}
  changed() {}
  flush() {
    return Promise.resolve(true)
  }
}
const db = new DatabaseSync(':memory:')
const context = {
  AppLock: { interactions: 0, touch() { this.interactions++ } },
  Scroller: Stub,
  DiaryPalette: Stub,
  DiaryFormat: Stub,
  DiarySaveService: Stub,
  DiaryStore: Stub,
  InsightsController: Stub,
  DEFAULT_HINTS: [],
  Edge: { Top: 0 },
  getContext: () => ({}),
  pickPhotos: async (index) => [
    index + '_11111111-1111-4111-8111-111111111111',
    index + '_22222222-2222-4222-8222-222222222222',
  ],
  discardPhoto: async () => {},
  DiarySpeech: class {
    constructor(update, done) {
      this.done = done
    }
    cancel() {}
    start() {}
  },
  DatabaseHelper: {
    getInstance: () => ({
      getStore: () => ({
        querySql: async (query, args) => {
          const entries = db
            .prepare(query)
            .all(...args)
            .map((row) => Object.values(row))
          let cursor = -1
          return {
            goToNextRow: () => ++cursor < entries.length,
            getString: (i) => entries[cursor][i],
            close() {},
          }
        },
      }),
    }),
  },
}
const {
  Diary,
  DiaryPage,
  CardManager,
  CardInsights,
  CardTemplate,
  CardItem,
  CardReport,
  CardRule,
  applyTemplate,
  selectTemplate,
  saveTemplate,
  deleteTemplate,
  defaultCards,
  standardCards,
  addCardGroup,
  moveCard,
  importTemplate,
  validCardLibrary,
  cardData,
  cardText,
  openCards,
  encodeCards,
  setCardText,
  checkTemplate,
  toggleCardDay,
  cardPhotos,
  validCards,
  attachPhotos,
} = new Function(...Object.keys(context), output.outputText)(...Object.values(context))

;(async () => {
  const lib = defaultCards()
  assert.equal(validCardLibrary(JSON.stringify(lib)), true)
  assert.equal(lib.templates.length, 6)
  for (const row of lib.templates) checkTemplate(row)
  lib.weekday = 'work'
  lib.weekend = 'life'
  lib.monthEnd = 'night'
  lib.dates.push(new CardRule('2024-02-29', 'simple'))
  assert.equal(selectTemplate(lib, '2024-02-29').id, 'simple')
  assert.equal(selectTemplate(lib, '2024-03-31').id, 'night')
  assert.equal(selectTemplate(lib, '2024-03-30').id, 'life')
  assert.equal(selectTemplate(lib, '2024-03-29').id, 'work')
  const legacy = new Diary('2024-02-29')
  legacy.fields[6] = '原有'
  legacy.photos = ['7_photo']
  const initial = openCards(legacy, lib, null)
  assert.deepEqual(
    initial.template.items.map((row) => row.id),
    ['4', '5', '6', '7', '0', '1', '2', '3'],
  )
  const simple = lib.templates[1]
  const switched = applyTemplate(legacy, initial, simple, null)
  assert.deepEqual(
    switched.template.items.filter((row) => row.hidden).map((row) => row.id),
    ['6', '7'],
  )
  assert.equal(legacy.fields[6], '原有')
  const day = new Diary('2024-03-29')
  const work = lib.templates.find((row) => row.id === 'work')
  const before = setCardText(openCards(day, lib, null), 'c-check', '- [x] 完成\n- [ ] 阅读')
  const today = openCards(day, lib, before)
  assert.equal(cardText(today, 'c-check'), '- [ ] 阅读')
  assert.equal(day.cards, '')
  const clear = setCardText(today, 'c-check', '')
  assert.equal(cardText(applyTemplate(day, clear, work, before), 'c-check'), '')
  const copy = JSON.parse(JSON.stringify(work))
  copy.items.find((row) => row.id === 'c-progress').carry = 'copy'
  const zero = setCardText(before, 'c-progress', '0')
  const inherited = applyTemplate(day, today, copy, zero)
  assert.equal(cardText(inherited, 'c-progress'), '0')
  const removed = applyTemplate(day, inherited, simple, null)
  assert.equal(removed.template.items.find((row) => row.id === 'c-progress').hidden, true)
  assert.equal(cardText(applyTemplate(day, removed, work, null), 'c-progress'), '0')
  day.cards = encodeCards(inherited)
  const revised = saveTemplate(lib, copy)
  assert.equal(revised.templates.find((row) => row.id === 'work').version, 2)
  assert.equal(openCards(day, revised, null).template.version, 1)
  assert.equal(deleteTemplate(revised, 'work').weekday, '')
  assert.equal(deleteTemplate(revised, 'simple').dates.length, 0)
  assert.throws(() => importTemplate(day.cards))
  assert.throws(() => importTemplate(JSON.stringify({ ...copy, values: [] })))
  assert.throws(() => encodeCards(setCardText(inherited, 'c-progress', '101')))
  assert.throws(() => encodeCards(setCardText(inherited, 'c-check', 'x'.repeat(262144))))
  const many = new CardTemplate(
    'many',
    '多项',
    Array.from({ length: 64 }, (_, i) => new CardItem('c-' + i, '项' + i)),
  )
  assert.throws(() => applyTemplate(day, removed, many, null))
  assert.equal(day.cards, encodeCards(inherited))
  const grouped = addCardGroup(simple, work.items.slice(0, 4), '步骤')
  assert.deepEqual(
    moveCard(grouped.items, 1, -1, true).map((item) => item.id),
    ['0', '1', '2', '3', '4'],
  )
  const editor = new CardManager()
  editor.open(grouped)
  editor.hide(1, true)
  assert.equal(editor.draft.items.filter((item) => item.hidden).length, 4)
  assert.equal(
    grouped.items.some((item) => item.hidden),
    false,
  )
  const report = new CardReport('工作', '', 0)
  report.collect(day.day, cardData(day.cards), day.fields)
  assert.equal(report.matched, 2)
  assert.equal([...report.metrics.values()].find((row) => row.kind === 'progress').minimum, 0)
  db.exec(
    `CREATE TABLE diary(day,cards,plan,action,review,improve,journal,positives,negatives,lessons,removed)`,
  )
  const insert = db.prepare("INSERT INTO diary VALUES (?,?,'','','','','','','','',?)")
  insert.run(day.day, day.cards, 0)
  insert.run('2024-03-28', day.cards, 1)
  const search = new CardInsights()
  search.active = true
  search.end = '2024-03-31'
  search.filter = '待办'
  search.term = '阅读'
  await search.search(0)
  assert.equal(search.message, '')
  assert.deepEqual(
    search.data.hits.map((row) => row.day),
    [day.day],
  )
  assert.equal(toggleCardDay('15', 3), '135')
  assert.equal(toggleCardDay('135', 3), '15')
  assert.equal(toggleCardDay('7', 7), '')
  const week = defaultCards()
  week.defaultId = 'work'
  const checkCard = week.templates[2].items.find((item) => item.id === 'c-check')
  checkCard.days = '17'
  checkCard.seed = '- [ ] 今日默认'
  const hiddenDay = new Diary('2024-03-30')
  const hiddenCards = openCards(hiddenDay, week, before)
  assert.equal(hiddenCards.template.items.find((item) => item.id === 'c-check').hidden, true)
  assert.equal(cardText(hiddenCards, 'c-check'), '')
  assert.equal(checkCard.hidden, undefined)
  assert.equal(
    cardText(applyTemplate(hiddenDay, hiddenCards, week.templates[2], before), 'c-check'),
    '- [ ] 阅读',
  )
  const doneList = setCardText(before, 'c-check', '- [x] 完成')
  for (const key of ['2024-03-31', '2024-04-01']) {
    const auto = openCards(new Diary(key), week, doneList)
    assert.equal(cardText(auto, 'c-check'), checkCard.seed)
  }
  hiddenDay.cards = encodeCards(hiddenCards)
  checkCard.days = '6'
  assert.equal(
    openCards(hiddenDay, week, before).template.items.find((item) => item.id === 'c-check').hidden,
    true,
  )
  const restored = new Diary('2024-03-30')
  const explicit = applyTemplate(restored, hiddenCards, week.templates[2], before)
  restored.cards = encodeCards(explicit)
  checkCard.days = '1'
  assert.equal(
    openCards(restored, week, before).template.items.find((item) => item.id === 'c-check').hidden,
    undefined,
  )
  assert.equal(cardText(openCards(restored, week, before), 'c-check'), '- [ ] 阅读')
  assert.equal(openCards(legacy, week, before).template.id, 'daily')
  assert.equal(
    importTemplate(JSON.stringify(week.templates[2])).items.find((row) => row.id === 'c-check').days,
    '1',
  )
  checkCard.days = '61'
  assert.equal(validCardLibrary(JSON.stringify(week)), false)
  const drag = new CardManager()
  drag.open(grouped)
  const order = drag.draft.items.map((item) => item.id)
  for (let i = 0; i < order.length; i++) drag.measureRow(order[i], i * 100, 90)
  drag.beginDrag(0)
  drag.dragBy(201)
  drag.finishDrag(true)
  assert.deepEqual(
    drag.draft.items.map((row) => row.id),
    [...order.slice(1, 3), order[0], ...order.slice(3)],
  )
  assert.deepEqual(
    drag.undo[0].items.map((row) => row.id),
    order,
  )
  drag.beginDrag(3)
  drag.dragBy(-205)
  drag.finishDrag(false)
  assert.equal(drag.undo.length, 1)
  const variable = new CardManager()
  variable.open(grouped)
  let top = 0
  const heights = [82, 173, 85, 113, 91]
  order.forEach((id, i) => {
    variable.measureRow(id, top, heights[i])
    top += heights[i] + 10
  })
  variable.viewport = 320
  let scrolled = 0
  variable.scroll.currentOffset = () => ({ yOffset: scrolled })
  variable.scroll.scrollBy = (_x, dy) => {
    scrolled += dy
  }
  variable.beginDrag(0)
  variable.dragBy(258)
  variable.scrollDrag()
  assert.equal(scrolled, 12)
  assert.equal(variable.rowShift(0), 270)
  assert.equal(variable.rowShift(1), -92)
  variable.finishDrag(true)
  assert.equal(variable.draft.items[2].id, order[0])
  variable.beginDrag(2)
  variable.finishDrag(true)
  assert.equal(variable.undo.length, 1)
  console.log('逐卡星期规则、隐藏恢复、历史与库隔离、未完成清单回退、拖动排序与取消通过')
  const album = new DiaryPage()
  album.entry = new Diary('2024-03-30')
  album.appUnlocked = true
  album.entry.photos = ['4_33333333-3333-4333-8333-333333333333']
  const photo = new CardItem('c-photo', '照片', 'photo')
  photo.stats = true
  album.notify = () => {}
  assert.equal(await album.applyCards(new CardTemplate('gallery', '相册', [photo])), true)
  await album.addPhotos(4, 'c-photo')
  const names = album.entry.photos
  assert.equal(names.length, 3)
  assert.equal(album.emptyLabel(), '折叠空卡')
  assert.deepEqual(cardPhotos(album.cards, names, ''), [names[0]])
  assert.deepEqual(cardPhotos(album.cards, names, 'c-photo'), names.slice(1))
  assert.equal(validCards(album.entry.cards, ['4_a', '5_b', '4_c']), false)
  assert.throws(() => attachPhotos(album.cards, 'c-photo', 2, 1))
  const photoStats = new CardReport('照片', '', 0)
  photoStats.collect(album.entry.day, album.cards, album.entry.fields)
  assert.equal([...photoStats.metrics.values()][0].sum, 2)
  const interactions = context.AppLock.interactions
  assert(album.changeCard('c-photo', '图片标题'))
  assert.equal(context.AppLock.interactions, interactions + 1)
  assert.equal(await album.applyCards(simple), true)
  assert.equal(album.cards.template.items.find((item) => item.id === 'c-photo').hidden, true)
  assert.deepEqual(cardPhotos(album.cards, names, 'c-photo'), names.slice(1))
  await album.removePhoto(names[0])
  assert.deepEqual(
    cardData(album.entry.cards).attachments.map((item) => item.index),
    [0, 1],
  )
  let saveCount = 0
  album.flush = async () => ++saveCount === 1
  await album.removePhoto(names[1])
  assert.deepEqual(cardPhotos(album.cards, album.entry.photos, 'c-photo'), names.slice(1))
  album.flush = async () => true
  await album.removePhoto(names[1])
  assert.deepEqual(cardPhotos(album.cards, album.entry.photos, 'c-photo'), [names[2]])
  assert.equal(cardText(album.cards, 'c-photo'), '图片标题')
  console.log('自定义图片和随笔隔离、快照、切换隐藏、统计、删除重映射及失败回滚通过')
  const journal = new DiaryPage()
  journal.appUnlocked = true
  journal.entry = new Diary('2024-03-20')
  journal.entry.fields[0] = '继承计划'
  journal.change(0, '手写计划')
  assert.equal(journal.entry.manualPlan, true)
  journal.editStep(false)
  assert.equal(journal.entry.fields[0], '继承计划')
  assert.equal(journal.entry.manualPlan, false)
  journal.editStep(true)
  assert.equal(journal.entry.manualPlan, true)
  journal.change(4, '今天')
  journal.change(4, '今天天气真好')
  journal.editStep(false)
  assert.equal(journal.entry.fields[4], '')
  journal.change(4, '新的随笔')
  assert.equal(journal.canRedo, false)
  journal.foldEmpty()
  assert(!journal.collapsed.includes('4'))
  assert(journal.collapsed.includes('1'))
  journal.foldEmpty()
  assert.deepEqual(journal.collapsed, [])
  assert(await journal.applyCards(work))
  assert.equal(journal.canUndo, false)
  await journal.quickJournal()
  assert.equal(journal.focusCard, '4')
  assert.equal(journal.entry.fields[4], '新的随笔')
  assert.equal(
    journal.visibleCards(false).some((item) => item.id === '4'),
    true,
  )
  journal.changeCard('c-progress', '86')
  journal.editStep(false)
  assert.equal(cardText(journal.cards, 'c-progress'), '')
  journal.editStep(true)
  assert.equal(cardText(journal.cards, 'c-progress'), '86')
  assert.equal(journal.focusCard, 'c-progress')
  journal.ready = true
  journal.appUnlocked = false
  journal.gateChanged()
  assert.equal(journal.canUndo, false)
  assert.equal(journal.canRedo, false)
  console.log('文字撤销重做、继承恢复、空卡折叠、快速随笔及锁定清理通过')
  const page = new DiaryPage()
  page.appUnlocked = true
  page.entry = day
  page.resetCards(inherited)
  page.focusOn('c-check')
  assert.deepEqual(
    page.shownCards().map((row) => row.id),
    ['c-check'],
  )
  page.dictate(8, 'c-check')
  const stale = page.speech
  page.cancelSpeech()
  stale.done('取消转写', '')
  assert.equal(cardText(page.cards, 'c-check'), '- [ ] 阅读')
  page.dictate(8, 'c-check')
  page.speech.done('听写', '')
  assert.equal(cardText(page.cards, 'c-check'), '- [ ] 阅读\n听写')
  assert.equal(await page.applyCards(simple), true)
  assert.equal(await page.applyCards(page.undoTemplate, true), true)
  assert.equal(cardText(page.cards, 'c-check'), '- [ ] 阅读\n听写')
  assert.equal(page.undoTemplate, null)
  let count = 0
  page.flush = async () => ++count === 1
  page.notify = () => {}
  const old = page.entry.cards
  assert.equal(await page.applyCards(simple), false)
  assert.equal(page.entry.cards, old)
  console.log('卡片预设、日期优先级、快照、继承、隐藏、组合、导入、统计检索、专注、听写与失败回滚通过')
})().catch((error) => {
  console.error(error)
  process.exit(1)
})
