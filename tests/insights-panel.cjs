process.chdir(__dirname + '/../apps/harmonyos/entry/src/main/ets')
const ts = require('typescript'),
  fs = require('fs'),
  assert = require('node:assert/strict')
function read(path) {
  return fs
    .readFileSync(path + '.ets', 'utf8')
    .replace(/^import [\s\S]*? from .*$/gm, '')
    .replace(/^export /gm, '')
}
const prefix = read('components/InsightsPanel')
  .split('  @Builder')[0]
  .replace(/@Component/g, '')
  .replace('struct InsightsPanel', 'class InsightsPanel')
  .replace(/@(State|StorageProp\([^)]*\)) /g, '')
const checklist = read('components/Checklist')
  .split('struct Checklist {')[1]
  .split('  @Builder')[0]
  .replace(/@(State|Prop|StorageProp\([^)]*\)) /g, '')
const layoutEditor = read('components/ReviewLayoutEditor')
  .split('  build()')[0]
  .replace(/@Component/g, '')
  .replace('struct ReviewLayoutEditor', 'class ReviewLayoutEditor')
  .replace(/@(State|StorageProp\([^)]*\)) /g, '')
const source = [
  read('model/Diary'),
  read('model/Tasks'),
  read('model/Insights'),
  prefix + '}',
  'class Checklist {' + checklist + '}',
  layoutEditor + '}',
  'return {InsightsPanel, Checklist, ReviewLayoutEditor}',
].join('\n')
const output = ts.transpileModule(source, {
  reportDiagnostics: true,
  compilerOptions: { target: ts.ScriptTarget.ES2022 },
})
assert.deepEqual(output.diagnostics, [])
class Stub {}
let backups = 0
const {
  InsightsPanel: Panel,
  Checklist,
  ReviewLayoutEditor,
} = new Function('InsightsStore', 'DiaryPalette', 'Scroller', 'queueBackup', output.outputText)(
  Stub,
  Stub,
  Stub,
  () => backups++,
)
;(async () => {
  const editor = new ReviewLayoutEditor()
  editor.aboutToAppear()
  editor.move(3, -1)
  editor.toggle('6')
  editor.toggle('c-energy')
  editor.draft.titles[2] = '我的检查'
  assert.deepEqual(editor.draft.order, [0, 1, 3, 2])
  assert.deepEqual(editor.source.order, [0, 1, 2, 3])
  assert(editor.source.sources.includes('6'))
  assert(!editor.draft.sources.includes('6'))
  assert(editor.draft.sources.includes('c-energy'))
  assert.notEqual(editor.source.titles[2], editor.draft.titles[2])
  editor.draft.titles[0] = ''
  await editor.save()
  assert.match(editor.error, /栏目填写名称/)
  const panel = new Panel()
  let returned = false,
    pending,
    writes = []
  panel.store.save = async (entry) => {
    writes.push(entry.fields.slice())
    await new Promise((resolve) => (pending = resolve))
  }
  panel.onBack = () => {
    returned = true
  }
  panel.edit(1, '第一版')
  const flushing = panel.flush()
  panel.edit(1, '修改')
  const leaving = panel.leave('')
  assert.equal(returned, false)
  pending()
  await new Promise((r) => setImmediate(r))
  assert.equal(returned, false)
  pending()
  await leaving
  assert.equal(returned, true)
  assert.equal(await flushing, true)
  assert.deepEqual(
    writes.map((w) => w[1]),
    ['第一版', '修改'],
  )
  returned = false
  panel.store.save = async () => {
    throw Error('disk full')
  }
  panel.edit(3, '待重试')
  await panel.leave('')
  assert.equal(returned, false)
  assert.equal(panel.status, '未保存，请重试')
  assert.equal(panel.periods.fields[3], '待重试')
  panel.store.save = async (entry) => {
    writes.push(entry.fields.slice())
  }
  await panel.leave('')
  assert.equal(returned, true)
  assert.equal(writes[2][3], '待重试')
  assert.equal(backups, 3)
  panel.periods.start = '2024-02-26'
  panel.edit(2, '锁定前')
  panel.store.save = async () => {
    throw Error('lock failure')
  }
  assert.equal(await panel.flush(), false)
  const rebuilt = new Panel()
  rebuilt.store.layout = async () => rebuilt.reviewLayout
  rebuilt.store.reviewSources = async () => rebuilt.material
  let calls = 0
  rebuilt.store.summaries = async () => {
    calls++
    return []
  }
  await rebuilt.prepare('search', '2024-03-01', 'week')
  assert.equal(calls, 0)
  await rebuilt.prepare('stats', '2024-02-01', 'week')
  await rebuilt.prepare('review', '2024-03-01', 'week')
  assert.equal(calls, 1)
  assert.equal(rebuilt.periods.fields[2], '锁定前')
  rebuilt.store.save = async () => {}
  assert.equal(await rebuilt.flush(), true)
  assert.equal(backups, 4)
  await rebuilt.configureReview()
  assert(rebuilt.configuring)
  rebuilt.store.saveLayout = async () => {
    throw Error('full')
  }
  assert.equal(await rebuilt.saveLayout(rebuilt.reviewLayout), false)
  assert(rebuilt.configuring)
  rebuilt.store.saveLayout = async () => {}
  assert.equal(await rebuilt.saveLayout(rebuilt.reviewLayout), true)
  assert(!rebuilt.configuring)
  rebuilt.tab = 'review'
  rebuilt.kind = 'quarter'
  rebuilt.anchor = '2024-12-31'
  assert.equal(rebuilt.step(1), '2025-01-01')
  assert.match(rebuilt.label(), /第 4 季度/)
  await rebuilt.prepare('stats', '2023-12-31', 'week')
  assert.equal(calls, 2)
  const list = new Checklist()
  list.day = '2024-03-01'
  list.active = true
  list.plan = ''
  list.change = (index, text) => {
    list.plan = text
  }
  let release
  list.store.draft = () =>
    new Promise((resolve) => {
      release = resolve
    })
  const reading = list.restore()
  list.store.saveDraft = async () => true
  await list.typeTask('刚输入')
  release('旧草稿')
  await reading
  assert.equal(list.input, '刚输入')
  list.submit()
  assert.equal(list.plan, '- [ ] 刚输入')
  assert.equal(list.input, '')
  console.log('lock recovery, backup, annual cache and checklist input OK')
  console.log('edits during pending writes, failing save, back guard and retry OK')
})().catch((error) => {
  console.error(error)
  process.exit(1)
})
