const assert = require('node:assert/strict')
const fs = require('node:fs')
const ts = require('typescript')
process.chdir(__dirname + '/../apps/harmonyos/entry/src/main/ets')

function load(module, methods, mocks) {
  const source = fs
    .readFileSync(module + '.ets', 'utf8')
    .replace(/^import .*$/gm, '')
    .replaceAll('export ', '')
  const result = ts.transpileModule(source + '\nreturn {' + methods + '}', {
    reportDiagnostics: true,
    compilerOptions: { target: ts.ScriptTarget.ES2022 },
  })
  assert.deepEqual(result.diagnostics, [])
  return Function(...Object.keys(mocks), result.outputText)(...Object.values(mocks))
}

async function reminders() {
  let authorized = false
  let reminder
  let publishCount = 0
  const service = load('common/DiaryReminder', 'configureReminder,reminderTime', {
    notificationManager: {
      isNotificationEnabled: async () => authorized,
      requestEnableNotification: async () => {},
    },
    reminderAgentManager: {
      ReminderType: { REMINDER_TYPE_ALARM: 2 },
      getAllValidReminders: async () => (reminder ? [reminder] : []),
      publishReminder: async (request) => {
        publishCount++
        reminder = { reminderId: 7, reminderReq: request }
      },
      updateReminder: async (id, request) => {
        assert.equal(id, 7)
        reminder.reminderReq = request
      },
      cancelReminder: async (id) => {
        assert.equal(id, 7)
        reminder = undefined
      },
    },
  })
  const context = { applicationInfo: { name: 'test' } }
  assert.equal(await service.reminderTime(), '')
  await assert.rejects(service.configureReminder(context, '21:00'), /disabled/)
  authorized = true
  await assert.rejects(service.configureReminder(context, '24:30'), /Invalid/)
  await service.configureReminder(context, '21:00')
  assert.equal(await service.reminderTime(), '21:00')
  await service.configureReminder(context, '08:03')
  assert.equal(await service.reminderTime(), '08:03')
  assert.equal(publishCount, 1)
  assert.equal(reminder.reminderReq.daysOfWeek.length, 7)
  await service.configureReminder(context, '')
  assert.equal(await service.reminderTime(), '')
  console.log('每日提醒授权、更新与取消通过')
}

async function images() {
  const cache = new Map()
  let reading = 0,
    peak = 0,
    opens = 0
  const { loadPixels } = load('common/DiaryPixels', 'loadPixels', {
    MediaStore: class {
      async cached(name) {
        return cache.get(name)
      }
      async cache(name, data) {
        cache.set(name, data)
      }
    },
    photoBuffer: async (name) => {
      opens++
      peak = Math.max(peak, ++reading)
      await new Promise((resolve) => setImmediate(resolve))
      reading--
      if (name === 'missing') throw Error('missing')
      return new ArrayBuffer(8)
    },
    image: {
      createImageSource: () => ({
        getImageInfo: async () => ({ size: { width: 4096, height: 2048 } }),
        createPixelMap: async (opts) => opts.desiredSize,
        release() {},
      }),
      createImagePacker: () => ({ packToData: async () => new ArrayBuffer(2), release() {} }),
    },
  })
  await assert.rejects(loadPixels('missing', false, () => true))
  const previews = await Promise.all(
    Array.from({ length: 40 }, (_, i) => loadPixels(String(i), false, () => i !== 39)),
  )
  assert.equal(peak, 2)
  assert.equal(previews[39], undefined)
  assert.equal(previews[0].width, 256)
  await loadPixels('0', false, () => true)
  assert.equal(opens, 40)
  assert.equal((await loadPixels('0', true, () => true)).width, 2048)
  assert.equal(opens, 41)
  console.log('缩略图缓存、并发上限、取消和原图重试通过')
}

async function backupQueue() {
  let scheduled = 0
  const timers = new Map()
  let runs = 0
  const { prepareBackup, queueBackup } = load('common/BackupQueue', 'prepareBackup,queueBackup', {
    DiaryStore: class {},
    setTimeout(fn, ms) {
      assert.equal(ms, 15000)
      timers.set(++scheduled, fn)
      return scheduled
    },
    clearTimeout(id) {
      timers.delete(id)
    },
    runAutoBackup: async () => {
      runs++
    },
  })
  prepareBackup({ getApplicationContext: () => ({}) })
  for (let i = 0; i < 10; i++) queueBackup()
  assert.equal(timers.size, 1)
  timers.get(scheduled)()
  assert.equal(runs, 1)
  console.log('连续编辑备份防抖通过')
}

function weatherClock() {
  const { DailyWeather, localDay } = load('model/Diary', 'DailyWeather,localDay', {})
  const source = fs.readFileSync('components/WeatherEditor.ets', 'utf8').split('  build()')[0]
    .replace(/^import .*$/gm, '').replace('@Component\nexport struct', 'class')
    .replace(/@(State|StorageProp\([^)]*\)) /g, '') + '}\nreturn WeatherEditor'
  const output = ts.transpileModule(source, {compilerOptions: {target: ts.ScriptTarget.ES2022}})
  const Editor = Function('DailyWeather','localDay','DiaryPalette','clockText',output.outputText)(
    DailyWeather, localDay, class {}, date => date.toTimeString().slice(0, 5))
  const editor = new Editor()
  editor.day = '2025-03-09'
  editor.timeInput = '02:30'
  editor.choice = '晴'
  editor.observation = {offsetMinutes: 540}
  let saved
  editor.onSave = value => { saved = value }
  editor.submit()
  assert.equal(saved?.captured, Date.UTC(2025, 2, 8, 17, 30))
  assert.equal(saved.day, editor.day)
  assert.equal(saved.localClock(), editor.timeInput)
  editor.observation = null
  saved = undefined
  editor.submit()
  if (new Date(2025, 2, 9, 2, 30).getHours() === 2) assert.equal(saved.localClock(), '02:30')
  else assert.equal(saved, undefined)
  console.log('补写天气保留原时区，本地夏令时跳时检查通过')
}

;(async () => {
  weatherClock()
  await reminders()
  await images()
  await backupQueue()
})().catch((error) => {
  console.error(error)
  process.exit(1)
})
