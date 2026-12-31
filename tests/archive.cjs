// 使用真实 SQLite、fflate 和 Node 加密算法模拟鸿蒙文件、数据库与密码接口。
// 测试刻意限制单次读写长度，保证归档读写可以处理短读和短写。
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
sql.exec(source('database/DatabaseHelper').split('const SQL_CREATE_TABLE = `')[1].split('`')[0])
const tmp = fs.mkdtempSync(require('node:path').join(require('node:os').tmpdir(), 'tests-diary-')),
  ctx = { filesDir: tmp }
let target = '',
  fail = false,
  corrupt = false
Object.assign(global, require('fflate'), {
  fileIo: {
    OpenMode: {
      WRITE_ONLY: fs.constants.O_WRONLY,
      READ_ONLY: fs.constants.O_RDONLY,
      CREATE: fs.constants.O_CREAT,
      EXCL: fs.constants.O_EXCL,
    },
    fsync: fs.fsyncSync,
    truncate: fs.ftruncateSync,
    open: (p, m) => ({ fd: fs.openSync(p, m) }),
    close: (f) => fs.closeSync(f.fd),
    listFile: fs.readdirSync,
    unlink: fs.unlinkSync,
    rename: fs.renameSync,
    read: (fd, b) => fs.readSync(fd, new Uint8Array(b), 0, Math.min(b.byteLength, 65535)),
    stat: fs.fstatSync,
    write: (fd, b) => {
      if (fail) throw Error('no space')
      if (corrupt) new Uint8Array(b)[0] ^= 2
      return fs.writeSync(fd, new Uint8Array(b), 0, Math.min(30787, b.byteLength))
    },
  },
  picker: {
    DocumentSaveOptions: class {},
    DocumentViewPicker: class {
      save() {
        fs.closeSync(fs.openSync(target, 'a'))
        return [target]
      }
    },
  },
})
cryptoFramework.createMd = () => {
  const hash = crypto.createHash('sha256')
  return { update: ({ data }) => hash.update(data), digest: () => ({ data: hash.digest() }) }
}
const code = [
  'model/Diary',
  'model/DiaryFormat',
  'database/DiarySchema',
  'database/DiaryStore',
  'database/NotebookStore',
  'common/DiaryPhotos',
  'common/PasswordCrypto',
  ...'ArchiveOutput BackupStream DiaryBackup AutoBackup PrivateBackup NotebookBackup ReviewBackup DiaryMerge DiaryExport DiaryZipImport'
    .split(' ')
    .map((f) => 'utils/' + f),
]
  .map((f) => (f.endsWith('NotebookStore') ? source(f).replaceAll('base64', 'notebookCodec') : source(f)))
  .join('\n')
const methods =
  'BackupStream,migrateDiary,DiaryStore,exportDiary,transferDiary,mergeFile,localBackups,setAutoEnabled,runAutoBackup,restoreLocal,photoBuffer,dayKey'
const m = Function(
  'DatabaseHelper',
  stripTypeScriptTypes(code) + ';return {' + methods + '}',
)({ getInstance: () => db })
const store = new m.DiaryStore(),
  noop = () => {},
  pw = 'secretpass'
async function restore(path, skip = false, password = pw) {
  const fd = fs.openSync(path, 'r')
  try {
    return await m.mergeFile(fd, store, path.endsWith('.zip'), password, noop, skip)
  } finally {
    fs.closeSync(fd)
  }
}
const count = (t) => sql.prepare('select count(*) as n from ' + t).get().n
const clear = () =>
  sql.exec(
    'delete from diary;delete from daily_weather;delete from diary_images;delete from diary_reviews;delete from private_diary;delete from notes;delete from notebooks',
  )
// 旧版没有随笔、评分和扩展段。独立生成这些归档，避免依赖开发机样本。
async function legacyArchives() {
  const path = tmp + '/legacy.pdca'
  const fd = fs.openSync(path, 'wx')
  try {
    const stream = await m.BackupStream.open(fd, pw, true)
    try {
      await stream.writeText('1')
      await stream.writeText(
        JSON.stringify({
          entry: {
            day: '2025-01-01',
            fields: ['次年计划', '', '', ''],
            manualPlan: true,
            photos: [],
            weather: '',
          },
          observation: null,
        }),
      )
      await stream.writeText('END')
    } finally {
      stream.close()
    }
  } finally {
    fs.closeSync(fd)
  }
  const html =
    '<!doctype html><title>PDCA 日记</title><body><small>2025-01-01 · 1 天</small>' +
    '<article><h2>2025-01-01</h2><small></small><h3>P · 计划</h3><p>次年计划</p>' +
    '<h3>D · 执行</h3><p>—</p><h3>C · 检查</h3><p>—</p><h3>A · 改进</h3><p>—</p></article></body></html>'
  const parts = []
  const zip = new Zip((err, chunk) => {
    if (err) throw err
    parts.push(chunk)
  })
  const file = new ZipDeflate('index.html', { level: 1 })
  zip.add(file)
  file.push(Buffer.from(html), true)
  zip.end()
  const zipped = tmp + '/legacy.zip'
  fs.writeFileSync(zipped, Buffer.concat(parts))
  return [path, zipped]
}

async function test() {
  await m.migrateDiary(db)
  sql.exec(`ALTER TABLE notes ADD COLUMN book_id TEXT DEFAULT 'default';
ALTER TABLE notes ADD COLUMN note_uuid TEXT;
CREATE UNIQUE INDEX note_uuid_idx ON notes(note_uuid);
CREATE TABLE notebooks(id TEXT PRIMARY KEY,name TEXT,salt TEXT,proof TEXT);
CREATE TABLE private_diary(stamp TEXT PRIMARY KEY,salt TEXT,encrypted TEXT);
CREATE TABLE diary_images(name TEXT,part INTEGER,data BLOB,PRIMARY KEY(name,part));
INSERT INTO private_diary VALUES ('key','local','proof'),('2025-01-01','','encrypted');
INSERT INTO notebooks VALUES ('default','默认','',''),('private','lock','salt','proof');
INSERT INTO notes (title,content,created_at,updated_at,book_id,note_uuid,deleted_at) VALUES
('a','Body',1,1,'default','1',0),('','locked',2,2,'private','2',0),('deleted','bin',1,1,'default','3',100);
INSERT INTO diary_reviews VALUES ('week','2024-12-30','','testreview','','',0);
INSERT INTO diary(day,plan,action,review,improve,weather,journal,photos,is_scored) VALUES
('2025-01-01','','hello','','','sunny','A<&>😀','["4_a","1_b","3_c"]',1),
('2025-01-02','','','','','','','[]',0)`)
  const images = [
    crypto.randomBytes(192 * 1024),
    crypto.randomBytes(192 * 1024 * 3 + 3),
    crypto.randomBytes(300),
  ]
  for (const [idx, name] of ['4_a', '1_b', '3_c'].entries()) {
    const img = images[idx]
    for (let i = 0; i * 196608 < img.length; i++)
      sql
        .prepare('insert into diary_images values(?,?,?)')
        .run(name, i, img.slice(i * 196608, (i + 1) * 196608))
  }
  const zipped = tmp + '/book.zip',
    backup = tmp + '/book.pdca'
  target = zipped
  console.log(await m.exportDiary(ctx, store, '', noop))
  target = backup
  console.log(await m.transferDiary(ctx, store, 'backup', pw, noop))
  const bytes = fs.readFileSync(backup)
  assert(!bytes.includes(Buffer.from('testreview')))
  await assert.rejects(m.transferDiary(ctx, store, 'backup', pw, noop), /Target exists/)
  assert.deepEqual(fs.readFileSync(backup), bytes)
  corrupt = true
  target = tmp + '/corrupt.zip'
  await assert.rejects(m.exportDiary(ctx, store, '', noop), /Verification/)
  corrupt = false
  clear()
  const traversal = fs.readFileSync(zipped)
  traversal.write('../bad.htm', 30)
  fs.writeFileSync(tmp + '/traversal.zip', traversal)
  await assert.rejects(restore(tmp + '/traversal.zip'))
  for (const path of [zipped, backup]) {
    clear()
    const bad = tmp + '/damaged' + (path === zipped ? '.zip' : '.pdca'),
      data = fs.readFileSync(path)
    data[data.length - (path === zipped ? 62 : 5)] ^= 1
    fs.writeFileSync(bad, data)
    await assert.rejects(restore(bad))
    assert.equal(count('diary'), 0)
    assert.equal(count('diary_images'), 0)
    if (path === backup) await assert.rejects(restore(backup, false, 'wrong'))
    console.log(await restore(path))
    let entry = await store.read('2025-01-01')
    assert(entry.scored)
    assert.equal(entry.score, 0)
    assert(!(await store.read('2025-01-02')).scored)
    assert.equal(entry.fields[4], 'A<&>😀')
    for (const [idx, sec] of [4, 1, 3].entries())
      assert.deepEqual(
        Buffer.from(await m.photoBuffer(entry.photos.find((n) => n.startsWith(sec + '_')))),
        images[idx],
      )
    sql.exec(
      "UPDATE diary SET action='本地修改' WHERE day='2025-01-01'; UPDATE diary_reviews SET action='本地复盘'",
    )
    console.log(await restore(path))
    assert.equal((await store.read('2025-01-01')).fields[1], '本地修改')
    assert.equal(count('diary_images'), 6)
    if (path === backup)
      assert.equal(sql.prepare('SELECT action FROM diary_reviews').get().action, '本地复盘')
    if (path === backup) {
      assert.equal(count('diary_reviews'), 1)
      assert.equal(count('private_diary'), 2)
      assert.equal(count('notes'), 2)
    }
  }
  clear()
  sql.exec(
    "insert into private_diary values('key','other','proof');insert into notebooks values('private','lock','new','proof')",
  )
  await assert.rejects(restore(backup), /Protected conflict/)
  assert.equal(count('diary'), 0)
  assert.equal(count('diary_reviews'), 0)
  await assert.rejects(restore(tmp + '/damaged.pdca', true))
  assert.equal(count('diary'), 0)
  assert.equal(count('diary_reviews'), 0)
  console.log(await restore(backup, true))
  assert.equal(count('notes'), 1)
  assert.equal(count('private_diary'), 1)
  for (const path of await legacyArchives()) {
    clear()
    console.log('legacy', await restore(path))
    assert.equal((await store.read('2025-01-01')).fields[0], '次年计划')
    assert.equal((await store.read('2025-01-01')).scored, false)
  }
  assert.equal((await m.localBackups(ctx)).length, 0)
  await m.runAutoBackup(ctx, store)
  assert.equal((await m.localBackups(ctx)).length, 0)
  await m.setAutoEnabled(true)
  for (let i = 1; i < 8; i++) fs.writeFileSync(tmp + '/auto-2021-01-0' + i + '.pdca', 'old')
  fail = true
  await assert.rejects(m.runAutoBackup(ctx, store))
  fail = false
  assert.equal((await m.localBackups(ctx)).length, 7)
  await Promise.all([m.runAutoBackup(ctx, store), m.runAutoBackup(ctx, store)])
  const autos = await m.localBackups(ctx)
  assert.equal(autos.length, 7)
  assert(autos[0].includes(m.dayKey(new Date())))
  await m.setAutoEnabled(false)
  clear()
  console.log(await m.restoreLocal(ctx, store, autos[0], noop, false))
  assert.equal((await store.read('2025-01-01')).fields[0], '次年计划')
  // 可选大包测试，单张图展开为超过 128 MiB 的 HTML，验证原先的整篇缓存上限已解除。
  if (process.env.ARCHIVE_STRESS === '1') {
    const block = crypto.randomBytes(192 * 1024)
    sql.exec(`UPDATE diary SET photos='["4_big"]' WHERE day='2025-01-01'`)
    const insert = sql.prepare('INSERT INTO diary_images VALUES(?,?,?)')
    for (let i = 0; i < 513; i++) insert.run('4_big', i, block)
    target = tmp + '/large.zip'
    await m.exportDiary(ctx, store, '', noop)
    clear()
    await restore(target)
    assert.equal(count('diary_images'), 513)
    const part = sql.prepare('SELECT data FROM diary_images WHERE part=?')
    for (let i = 0; i < 513; i++) assert.deepEqual(Buffer.from(part.get(i).data), block)
    console.log('128+ MiB streamed HTML OK')
  }
  console.log('archive simulation OK')
}
test().finally(() => {
  sql.close()
  fs.rmSync(tmp, { recursive: true, force: true })
})
