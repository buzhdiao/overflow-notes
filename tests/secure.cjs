// 仅执行 ArkTS 存储和页面控制逻辑。窗口、指纹和系统事件由本地模拟对象提供。
process.chdir(__dirname + '/../apps/harmonyos/entry/src/main')
const ts = require('typescript')
const stripTypeScriptTypes = (s) => ts.transpile(s, { target: ts.ScriptTarget.ES2022 })
const fs = require('node:fs'),
  assert = require('node:assert/strict')
const { DatabaseSync } = require('node:sqlite')
const source = (f) =>
  fs
    .readFileSync('ets/' + f + '.ets', 'utf8')
    .replace(/^import .*$/gm, '')
    .replaceAll('export ', '')
let queued = 0
global.queueBackup = () => {
  queued++
}
const storage = new Map()
global.AppStorage = { get: (key) => storage.get(key), setOrCreate: (key, value) => storage.set(key, value) }

const component = (f) =>
  source(f)
    .split('  @Builder')[0]
    .replace('@Entry', '')
    .replace('@Component\nstruct', 'class')
    .replaceAll('@State ', '')
    .replace(/@(StorageProp|Watch)\('[^']+'\) /g, '') + '}\n'
const code =
  [
    'common/PrivacyGuard',
    'common/NotebookFingerprint',
    'common/PasswordCrypto',
    'database/SecureRecords',
    'database/AppLock',
    'database/PrivateDiary',
    'model/DiaryFormat',
  ]
    .map(source)
    .join('\n') +
  source('database/NotebookStore').replaceAll('base64', 'bookCodec') +
  component('pages/NotebookPage') +
  component('components/PrivateDiaryPanel') +
  component('components/AppLockPanel')
const sql = new DatabaseSync(':memory:')
const db = {
  initialize() {},
  getStore() {
    return this
  },
  executeSql(s, args = []) {
    sql.prepare(s).run(...args)
  },
  querySql(s, args = []) {
    const rows = sql.prepare(s).all(...args)
    let i = -1
    return {
      goToFirstRow() {
        return !!rows[++i]
      },
      goToNextRow() {
        return !!rows[++i]
      },
      getBlob(n) {
        return this.getString(n)
      },
      getLong(n) {
        return this.getString(n)
      },
      getDouble(n) {
        return this.getString(n)
      },
      getString(n) {
        return Object.values(rows[i])[n]
      },
      close() {},
    }
  },
}
global.preferences = { getPreferencesSync: () => ({ getSync: (_key, fallback) => fallback }) }
global.util = { generateRandomUUID: require('node:crypto').randomUUID }
util.TextEncoder = class {
  encodeInto(t) {
    return new TextEncoder().encode(t)
  }
}
util.TextDecoder = { create: () => ({ decodeToString: (b) => new TextDecoder().decode(b) }) }
const crypto = require('node:crypto')
global.cryptoFramework = {
  createRandom: () => ({ generateRandom: (n) => ({ data: crypto.randomBytes(n) }) }),
  CryptoMode: { ENCRYPT_MODE: 1, DECRYPT_MODE: 2 },
  createKdf: () => ({
    generateSecret: (s) => ({
      data: crypto.pbkdf2Sync(s.password, s.salt, s.iterations, s.keySize, 'sha256'),
    }),
  }),
  createSymKeyGenerator: () => ({
    convertKey: (r) => ({
      key: Buffer.from(r.data),
      getEncoded() {
        return { data: Buffer.from(this.key) }
      },
      clearMem() {
        this.key.fill(0)
      },
    }),
  }),
  createCipher: () => ({
    init(mode, key, params) {
      this.enc = mode === 1
      this.c = (this.enc ? crypto.createCipheriv : crypto.createDecipheriv)(
        'aes-256-gcm',
        key.key,
        params.iv.data,
      )
      this.c.setAAD(params.aad.data)
      if (!this.enc) this.c.setAuthTag(params.authTag.data)
    },
    doFinal(input) {
      return {
        data: new Uint8Array(
          Buffer.concat([
            this.c.update(input.data),
            this.c.final(),
            this.enc ? this.c.getAuthTag() : Buffer.alloc(0),
          ]),
        ),
      }
    },
  }),
}
db.createTransaction = () => {
  sql.exec('BEGIN IMMEDIATE')
  return {
    commit: () => sql.exec('COMMIT'),
    rollback: () => sql.exec('ROLLBACK'),
    querySql: db.querySql,
    execute: (s, args) => db.executeSql(s, args),
  }
}
util.Base64Helper = class {
  encodeToStringSync(b) {
    return Buffer.from(b).toString('base64')
  }
  decodeSync(t) {
    return new Uint8Array(Buffer.from(t, 'base64'))
  }
}
sql.exec(
  "CREATE TABLE notes(title TEXT,content TEXT,pinned INTEGER DEFAULT 0,type TEXT DEFAULT 'note',updated_at INTEGER,created_at INTEGER)",
)
sql.exec(
  "INSERT INTO notes (title,content,created_at,updated_at) VALUES ('旧标题','旧正文',1,1);INSERT INTO notes (title,content,created_at,updated_at,type) VALUES ('卡片','不显示',1,1,'card')",
)
const hub = new (require('node:events').EventEmitter)()
let screenOff,
  privacy = false
global.commonEventManager = {
  createSubscriber: async (s) => s,
  subscribe: (s, cb) => (screenOff = cb),
  unsubscribe: (s) => (screenOff = null),
}
global.window = {
  getLastWindow: async () => ({
    getWindowProperties: () => ({ isPrivacyMode: privacy }),
    setWindowPrivacyMode: async (b) => {
      privacy = b
    },
  }),
}

global.DiaryPalette = class {}

let savedKey,
  approved = false,
  released = 0
const assertion = crypto.randomBytes(32)
global.asset = {
  Tag: new Proxy({}, { get: (_o, key) => key }),
  ReturnType: { ALL: 0, ATTRIBUTES: 1 },
  Accessibility: { DEVICE_UNLOCKED: 2 },
  AuthType: { ANY: 255 },
  ConflictResolution: { OVERWRITE: 0 },
  add: async (attrs) => {
    assert.equal(attrs.get('REQUIRE_PASSWORD_SET'), true)
    assert.equal(attrs.get('ACCESSIBILITY'), 2)
    assert.equal(attrs.get('AUTH_TYPE'), 255)
    savedKey = Buffer.from(attrs.get('SECRET'))
  },
  remove: async () => {
    savedKey = undefined
  },
  preQuery: async () => crypto.randomBytes(32),
  postQuery: async () => {
    released++
  },
  query: async (params) => {
    if (!savedKey) return []
    if (params.get('RETURN_TYPE') === 1) return [new Map()]
    assert.equal(params.get('AUTH_TOKEN'), assertion)
    return [new Map([['SECRET', Buffer.from(savedKey)]])]
  },
}
global.userAuth = {
  UserAuthType: { FINGERPRINT: 2 },
  AuthTrustLevel: { ATL1: 1 },
  UserAuthResultCode: { SUCCESS: 0 },
  getAvailableStatus() {},
  getUserAuthInstance(params) {
    assert.deepEqual(params.authType, [2])
    return {
      on(event, cb) {
        this.callback = cb
      },
      off() {},
      start() {
        this.callback.onResult({ result: approved ? 0 : 1, token: assertion })
      },
    }
  },
}
global.promptAction = { showToast() {} }
const {
  NotebookStore,
  BookNote,
  NotebookPage,
  PrivateDiary,
  PrivateDiaryPanel,
  AppLock,
  AppLockPanel,
  LockedDrafts,
} = Function(
  'DatabaseHelper',
  'relationalStore',
  'getContext',
  stripTypeScriptTypes(code) +
    ';return {NotebookStore,BookNote,NotebookPage,PrivateDiary,PrivateDiaryPanel,AppLock,AppLockPanel,LockedDrafts}',
)({ getInstance: () => db }, { ConflictResolution: {} }, () => ({
  eventHub: hub,
  filesDir: '/test',
  applicationInfo: { name: 'test' },
}))
const tick = () => new Promise((r) => setImmediate(r))
;(async () => {
  const pw = 'passwordOrig',
    fresh = 'NewPassword222'
  const books = new NotebookStore()
  await books.initialize()
  await books.initialize()
  await books.unlock((await books.books())[0], '')
  assert.equal((await books.notes()).length, 1)
  const original = (await books.notes())[0]
  const publicPage = new NotebookPage()
  global.router = { getParams: () => ({ bookId: 'default', noteId: original.id }) }
  await publicPage.openRoute()
  assert.equal(publicPage.title, '')
  publicPage.appUnlocked = true
  await publicPage.openRoute()
  assert.equal(publicPage.title, '旧标题')
  publicPage.content = '刚输入的内容'
  sql.exec("CREATE TRIGGER reject_delete BEFORE UPDATE OF deleted_at ON notes BEGIN SELECT RAISE(ABORT,'fail'); END")
  await publicPage.remove(false)
  assert.equal(publicPage.content, '刚输入的内容')
  assert.equal((await books.notes())[0].content, original.content)
  sql.exec('DROP TRIGGER reject_delete')
  await publicPage.remove(false)
  assert.equal((await books.notes(true))[0].content, '刚输入的内容')
  await books.restore(original.id)
  publicPage.closeBook()
  await books.create('locked', pw)
  let book = (await books.books())[1]
  for (let n = 0; n < 3; n++) await assert.rejects(books.unlock(book, 'bad'))
  assert((await books.retry(book)) > 0)
  await assert.rejects(books.unlock(book, pw))
  sql.exec('DELETE FROM unlock_failures')
  await books.unlock(book, pw)

  await books.configureFingerprint(true)
  books.lock()
  await assert.rejects(books.unlock(book, '', true))
  approved = true
  await books.unlock(book, '', true)
  assert.equal(released, 2)
  const note = new BookNote()
  note.title = 'private'
  note.content = 'private version 1'
  await books.save(note)
  note.content = 'private version 2'
  await books.save(note)
  assert.equal((await books.notes(false, note.id))[0].content, 'private version 1')
  await books.remove(note.id)
  assert.equal((await books.notes()).length, 0)
  await assert.rejects(books.removeEmptyBook())
  await assert.rejects(books.changePassword(book, 'bad', fresh))
  sql.exec("CREATE TRIGGER fail BEFORE UPDATE ON note_history BEGIN SELECT RAISE(ABORT, 'write'); END")
  await assert.rejects(books.changePassword(book, pw, fresh))
  sql.exec('DROP TRIGGER fail')
  assert(savedKey)
  assert.equal((await books.notes(true))[0].content, note.content)
  await books.changePassword(book, pw, fresh)
  assert.equal(savedKey, undefined)
  await assert.rejects(books.unlock(book, pw))
  book = (await books.books())[1]
  await assert.rejects(books.unlock(book, pw))
  await books.unlock(book, fresh)
  assert.equal((await books.notes(true))[0].content, note.content)
  await books.restore(note.id)
  assert.equal((await books.notes(false, note.id))[0].content, 'private version 1')
  sql.exec("CREATE TRIGGER fail BEFORE UPDATE ON notes BEGIN SELECT RAISE(ABORT, 'write'); END")
  note.content = 'private draft'
  const previousBackups = queued
  await assert.rejects(books.save(note))
  assert.equal(queued, previousBackups)
  assert.equal(sql.prepare('select count(*) n from locked_drafts').get().n, 1)
  for (const t of ['notes', 'note_history', 'locked_drafts'])
    assert(!JSON.stringify(sql.prepare('select * from ' + t).all()).includes('private'))
  books.lock()
  sql.exec('DROP TRIGGER fail')
  await books.unlock(book, fresh)
  assert.equal((await books.notes())[0].content, note.content)
  assert.equal(queued, previousBackups + 1)
  // BUG-02。草稿表本身写入失败，只剩内存密文。恢复后只回放一次，且允许改密。
  sql.exec("CREATE TRIGGER full BEFORE INSERT ON locked_drafts BEGIN SELECT RAISE(ABORT, 'full'); END")
  note.content = 'only in memory'
  await assert.rejects(books.save(note))
  books.lock()
  sql.exec('DROP TRIGGER full')
  sql.exec("CREATE TRIGGER fail BEFORE UPDATE ON notes BEGIN SELECT RAISE(ABORT, 'retry'); END")
  await assert.rejects(books.unlock(book, fresh))
  sql.exec('DROP TRIGGER fail')
  await books.unlock(book, fresh)
  assert.equal((await books.notes())[0].content, note.content)
  const historyCount = (await books.notes(false, note.id)).length
  await books.unlock(book, fresh)
  assert.equal((await books.notes(false, note.id)).length, historyCount)
  assert.equal((await new LockedDrafts(db, book.id).all()).size, 0)
  await books.changePassword(book, fresh, fresh)
  book = (await books.books())[1]
  await books.unlock(book, fresh)
  const race = new LockedDrafts(db, 'race')
  await race.put('item', 'old')
  sql.exec("CREATE TRIGGER full BEFORE INSERT ON locked_drafts BEGIN SELECT RAISE(ABORT, 'full'); END")
  await assert.rejects(race.put('item', 'new'))
  race.committed('item', 'old')
  assert.equal((await race.all()).get('item'), 'new')
  sql.exec('DROP TRIGGER full')

  assert.equal(await books.idleMinutes(), 5)
  await books.setIdleMinutes(1)
  const page = new NotebookPage()
  page.appUnlocked = true
  global.router = { getParams: () => ({ bookId: book.id, noteId: note.id }) }
  await page.openRoute()
  assert.equal(page.mode, 'shelf')
  await page.choose(book)
  assert.equal(privacy, true)
  page.password = fresh
  await page.enter()
  assert.equal(page.mode, 'list')
  page.edit(page.notes[0])
  page.content = '最新密文正文'
  await page.remove(false)
  const trashed = (await books.notes(true))[0]
  assert.equal(trashed.content, '最新密文正文')
  await books.restore(trashed.id)
  page.edit((await books.notes())[0])
  page.content = 'changed'
  screenOff()
  assert.equal(page.content, '')
  assert.equal(page.mode, 'shelf')
  while (page.busy) await tick()
  assert.equal((await books.notes())[0].content, 'changed')
  assert(!privacy)
  await page.choose(book)
  page.password = fresh
  await page.enter()
  assert.equal(page.idle, 1)
  page.edit(page.notes[0])
  page.content = 'idle draft'
  const timer = global.setTimeout
  let idleLock
  global.setTimeout = (fn, delay) => {
    assert.equal(delay, 60000)
    idleLock = fn
    return -1
  }
  page.touch()
  global.setTimeout = timer
  idleLock()
  assert.equal(page.mode, 'shelf')
  assert.equal(page.content, '')
  while (page.busy) await tick()
  assert.equal((await books.notes())[0].content, 'idle draft')
  for (let i = 0; i < 26; i++) {
    const entry = new BookNote()
    entry.title = 'batch ' + i
    await books.save(entry)
  }
  await page.choose(book)
  page.password = fresh
  await page.enter()
  assert.equal(page.notes.length, 24)
  await page.loadMore(false)
  assert.equal(page.notes.length, 27)
  assert.equal(new Set(page.notes.map((n) => n.id)).size, 27)
  page.closeBook()
  for (const item of await books.notes()) await books.remove(item.id)
  sql.exec('UPDATE notes SET deleted_at=1 WHERE deleted_at>0')
  assert.equal((await books.notes(true)).length, 0)
  assert.equal((await books.notes(false, note.id)).length, 0)
  await books.removeEmptyBook()
  console.log(
    'notebook old migration, waits, encrypted history, deletion, rollback, rekey, draft retry, guard, purge OK',
  )
  await PrivateDiary.initialize(db)
  const day = '2026-12-31'
  let diary = new PrivateDiary(day)
  await diary.unlock(pw, true)
  await diary.save('secret')
  sql.exec("CREATE TRIGGER fail BEFORE INSERT ON private_diary BEGIN SELECT RAISE(ABORT, 'write'); END")
  await assert.rejects(diary.save('keep this'))
  await assert.rejects(diary.close())
  sql.exec('DROP TRIGGER fail')
  diary = new PrivateDiary(day)
  assert.equal(await diary.unlock(pw, false), 'keep this')
  assert(diary.recovered)
  await diary.save('keep this')
  assert.equal((await diary.versions(false))[0].text, 'secret')
  await diary.save('')
  assert.equal((await diary.versions(true))[0].text, 'keep this')
  assert(await diary.blocksImport())
  sql.exec('DROP TABLE private_removed')
  await PrivateDiary.initialize(db)
  assert(await diary.blocksImport())
  await diary.allowImport()
  await PrivateDiary.initialize(db)
  assert.equal(await diary.blocksImport(), false)
  await diary.save('now')
  assert.equal(await diary.blocksImport(), false)
  assert(!JSON.stringify(sql.prepare('SELECT * FROM private_history').all()).includes('keep this'))
  sql.exec("CREATE TRIGGER fail BEFORE UPDATE ON private_history BEGIN SELECT RAISE(ABORT, 'write'); END")
  await assert.rejects(diary.changePassword(pw, fresh))
  sql.exec('DROP TRIGGER fail')
  assert.equal((await diary.versions(true))[0].text, 'keep this')
  await assert.rejects(diary.changePassword('bad', fresh))
  await diary.changePassword(pw, fresh)
  diary = new PrivateDiary(day)
  await assert.rejects(diary.unlock(pw, false))
  await assert.rejects(diary.versions(false))
  assert.equal(await diary.unlock(fresh, false), 'now')
  assert.equal((await diary.versions(false))[0].text, 'secret')
  const removed = (await diary.versions(true))[0]
  assert.equal(removed.text, 'keep this')
  await diary.save(removed.text, removed.id)
  assert.equal((await diary.versions(true)).length, 0)
  await diary.save('')
  sql.exec('UPDATE private_history SET recorded=1 WHERE removed=1')
  assert.equal((await diary.versions(true)).length, 0)
  await diary.save('keep this')
  await diary.close()
  await assert.rejects(diary.versions(false))
  const panel = new PrivateDiaryPanel()
  panel.day = day
  await panel.start()
  panel.password = fresh
  await panel.submit()
  assert.equal(panel.text, 'keep this')
  panel.updateItem(0, '秘密标题', '只在独立密文内')
  panel.updateItem(1, '另一张', '第二段')
  panel.moveItem(1, -1)
  assert.equal(panel.secrets[0].title, '另一张')
  panel.text = 'on exit'
  panel.revision++
  hub.emit('diaryBackground')
  assert.equal(panel.text, '')
  assert.equal(panel.secrets.length, 0)
  await tick()
  assert(!privacy)
  const panel2 = new PrivateDiaryPanel()
  panel2.day = day
  await panel2.start()
  panel2.password = fresh
  const pending = panel2.submit()
  screenOff()
  await pending
  assert.equal(panel2.text, '')
  const panel3 = new PrivateDiaryPanel()
  panel3.day = day
  await panel3.start()
  panel3.password = fresh
  await panel3.submit()
  assert.equal(panel3.text, 'on exit')
  assert.deepEqual(panel3.secrets, [{title:'另一张',text:'第二段'},{title:'秘密标题',text:'只在独立密文内'}])
  assert.equal(panel3.secretText().startsWith('PDCA-PRIVATE-CARDS:1\n'), true)
  assert(!JSON.stringify(sql.prepare('SELECT * FROM private_diary').all()).includes('秘密标题'))
  panel3.secrets = []
  panel3.changeSecret()
  await panel3.browse(false)
  assert(panel3.versions.length > 0)
  panel3.exit()
  assert.equal(panel3.versions.length, 0)
  await tick()
  console.log('private rekey, pending save retry, background, late unlock, screen off OK')
  const ctx = { eventHub: hub }
  const firstInit = AppLock.initialize(ctx)
  assert.equal(storage.get('appUnlocked'), false)
  await firstInit
  assert.equal(storage.get('appUnlocked'), false)
  await assert.rejects(AppLock.setIdle(1))
  const cancelled = AppLock.configure('', 'cancelled password')
  hub.emit('diaryBackground')
  await assert.rejects(cancelled)
  assert.equal(storage.get('appUnlocked'), false)
  const appPassword = 'different application lock'
  const settings = new AppLockPanel()
  settings.status = 'disabled'
  settings.next = appPassword
  settings.repeat = 'wrong'
  await settings.submit()
  assert.equal(storage.get('appLockState'), 'disabled')
  settings.repeat = appPassword
  await settings.submit()
  assert.equal(settings.next, '')
  assert.equal(storage.get('appUnlocked'), true)
  await AppLock.initialize(ctx)
  assert.equal(storage.get('appUnlocked'), false)
  await assert.rejects(AppLock.unlock(fresh))
  assert.equal(storage.get('appUnlocked'), false)
  await assert.rejects(AppLock.configure('', 'replace existing password'))
  await assert.rejects(AppLock.unlock(appPassword, true))
  await AppLock.unlock(appPassword)
  await AppLock.unlock(appPassword, true)
  await AppLock.setIdle(1)
  assert.equal(storage.get('appIdle'), 1)
  await AppLock.setIdle(0)
  assert.equal(storage.get('appUnlocked'), true)
  screenOff()
  assert.equal(storage.get('appUnlocked'), false)
  const delayed = AppLock.unlock(appPassword)
  hub.emit('diaryBackground')
  await assert.rejects(delayed)
  assert.equal(storage.get('appUnlocked'), false)
  await AppLock.unlock(appPassword)
  await assert.rejects(AppLock.configure(fresh, 'new application lock'))
  await AppLock.configure(appPassword, 'new application lock')
  hub.emit('diaryBackground')
  assert.equal(storage.get('appUnlocked'), false)
  await assert.rejects(AppLock.unlock(appPassword))
  const query = db.querySql
  db.querySql = () => {
    throw new Error('read failure')
  }
  await AppLock.initialize(ctx)
  assert.equal(storage.get('appUnlocked'), false)
  assert.equal(storage.get('appLockState'), 'error')
  await assert.rejects(AppLock.unlock('new application lock'))
  db.querySql = query
  await AppLock.initialize(ctx)
  await AppLock.unlock('new application lock')
  await assert.rejects(AppLock.configure('new application lock', ''))
  assert.equal(storage.get('appLockState'), 'enabled')
  const stillPrivate = new PrivateDiary(day)
  await assert.rejects(stillPrivate.unlock('new application lock', false))
  assert.equal(await stillPrivate.unlock(fresh, false), 'on exit')
  const other = new PrivateDiary('2026-12-30')
  await other.unlock(fresh, false)
  await other.save('other day')
  await other.close()
  sql.exec("CREATE TRIGGER fail BEFORE DELETE ON private_history BEGIN SELECT RAISE(ABORT, 'write'); END")
  await assert.rejects(stillPrivate.eraseDay())
  assert(sql.prepare('SELECT 1 FROM private_diary WHERE stamp=?').get(day))
  sql.exec('DROP TRIGGER fail')
  assert.equal(await stillPrivate.blocksImport(), false)
  await stillPrivate.eraseDay()
  assert(await stillPrivate.blocksImport())
  assert.deepEqual(await stillPrivate.versions(true), [])
  assert.deepEqual(await stillPrivate.versions(false), [])
  await stillPrivate.close()
  await assert.rejects(stillPrivate.eraseDay())
  const reopened = new PrivateDiary(day)
  assert.equal(await reopened.unlock(fresh, false), '')
  await reopened.allowImport()
  assert.equal(await reopened.blocksImport(), false)
  await reopened.close()
  await assert.rejects(reopened.allowImport())
  assert(sql.prepare('SELECT 1 FROM private_diary WHERE stamp=?').get('2026-12-30'))
  console.log(
    'memory-only draft, independent lock, fingerprint, page loading, idle lock, private history + trash OK',
  )
})()
