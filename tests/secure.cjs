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
global.AppStorage = { get: () => ({}) }

const component = (f) =>
  source(f)
    .split('  @Builder')[0]
    .replace('@Entry', '')
    .replace('@Component\nstruct', 'class')
    .replaceAll('@State ', '')
    .replaceAll("@StorageProp('diaryPalette') ", '') + '}\n'
const code =
  [
    'common/PrivacyGuard',
    'common/NotebookFingerprint',
    'common/PasswordCrypto',
    'database/SecureRecords',
    'database/PrivateDiary',
    'model/DiaryFormat',
  ]
    .map(source)
    .join('\n') +
  source('database/NotebookStore').replaceAll('base64', 'bookCodec') +
  component('pages/NotebookPage') +
  component('components/PrivateDiaryPanel')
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
const { NotebookStore, BookNote, NotebookPage, PrivateDiary, PrivateDiaryPanel } = Function(
  'DatabaseHelper',
  'relationalStore',
  'getContext',
  stripTypeScriptTypes(code) + ';return {NotebookStore,BookNote,NotebookPage,PrivateDiary,PrivateDiaryPanel}',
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
  assert.equal(publicPage.title, '旧标题')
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
  await assert.rejects(books.save(note))
  assert.equal(sql.prepare('select count(*) n from locked_drafts').get().n, 1)
  for (const t of ['notes', 'note_history', 'locked_drafts'])
    assert(!JSON.stringify(sql.prepare('select * from ' + t).all()).includes('private'))
  books.lock()
  sql.exec('DROP TRIGGER fail')
  await books.unlock(book, fresh)
  assert.equal((await books.notes())[0].content, note.content)
  const page = new NotebookPage()
  global.router = { getParams: () => ({ bookId: book.id, noteId: note.id }) }
  await page.openRoute()
  assert.equal(page.mode, 'shelf')
  await page.choose(book)
  assert.equal(privacy, true)
  page.password = fresh
  await page.enter()
  assert.equal(page.mode, 'list')
  page.edit(page.notes[0])
  page.content = 'changed'
  screenOff()
  assert.equal(page.content, '')
  assert.equal(page.mode, 'shelf')
  while (page.busy) await tick()
  assert.equal((await books.notes())[0].content, 'changed')
  assert(!privacy)
  await books.remove(note.id)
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
  await assert.rejects(diary.changePassword('bad', fresh))
  await diary.changePassword(pw, fresh)
  diary = new PrivateDiary(day)
  await assert.rejects(diary.unlock(pw, false))
  assert.equal(await diary.unlock(fresh, false), 'keep this')
  await diary.close()
  const panel = new PrivateDiaryPanel()
  panel.day = day
  await panel.start()
  panel.password = fresh
  await panel.submit()
  assert.equal(panel.text, 'keep this')
  panel.text = 'on exit'
  panel.revision++
  hub.emit('diaryBackground')
  assert.equal(panel.text, '')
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
  panel3.exit()
  console.log('private rekey, pending save retry, background, late unlock, screen off OK')
})()
