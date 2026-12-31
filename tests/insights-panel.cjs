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
const source = read('model/Diary') + '\n' + read('model/Insights') + '\n' + prefix + '}\nreturn InsightsPanel'
const output = ts.transpileModule(source, {
  reportDiagnostics: true,
  compilerOptions: { target: ts.ScriptTarget.ES2022 },
})
assert.deepEqual(output.diagnostics, [])
class Stub {}
const Panel = new Function('InsightsStore', 'DiaryPalette', 'Scroller', output.outputText)(Stub, Stub, Stub)
;(async () => {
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
  console.log('edits during pending writes, failing save, back guard and retry OK')
})().catch((error) => {
  console.error(error)
  process.exit(1)
})
