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
let taskScans = 0
const db = {
  initialize() {},
  getStore() {
    return this
  },
  executeSql(s, args = []) {
    sql.prepare(s).run(...args)
  },
  querySql(s, args = []) {
    if (s.includes('UNION ALL SELECT source,task')) taskScans++
    const rows = sql.prepare(s).all(...args)
    let i = -1
    return {
      goToFirstRow() {
        return !!rows[++i]
      },
      goToNextRow() {
        return !!rows[++i]
      },
      isColumnNull(n) {
        return this.getString(n) === null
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
      NOFOLLOW: fs.constants.O_NOFOLLOW,
    },
    fsync: fs.fsyncSync,
    truncate: fs.ftruncateSync,
    open: (p, m) => ({ fd: fs.openSync(p, m) }),
    close: (f) => fs.closeSync(f.fd),
    listFile: fs.readdirSync,
    unlink: fs.unlinkSync,
    rename: fs.renameSync,
    read: (fd, b, options) => {
      assert(b.byteLength <= 192 * 1024)
      return fs.readSync(fd, new Uint8Array(b), 0, Math.min(b.byteLength, 65535), options?.offset)
    },
    stat: fs.fstatSync,
    write: (fd, b) => {
      assert(b.byteLength <= 192 * 1024)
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
  'model/Tasks',
  'database/DeferredPlan',
  'model/Diary',
  'model/DiaryFormat',
  'database/DiarySchema',
  'database/DiaryStore',
  'database/DiaryHistory',
  'common/BlockIO',
  'common/DiaryPhotos',
  'common/PasswordCrypto',
  ...'ArchiveZip ArchiveOutput BackupStream DiaryBackup AutoBackup PrivateBackup NotebookBackup ReviewBackup DiaryMerge DiaryExport DiaryZipImport'
    .split(' ')
    .map((f) => 'utils/' + f),
]
  .map(source)
  .join('\n')
const methods =
  'deriveKey,seal,unseal,BackupStream,migrateDiary,DiaryStore,DiaryHistory,exportDiary,saveBackup,ArchiveSource,RestoreOptions,localSource,autoStatus,mergeFile,localBackups,setAutoEnabled,runAutoBackup,restoreLocal,photoBuffer,migratePhotos,dayKey'
const m = Function(
  'DatabaseHelper',
  stripTypeScriptTypes(code) + ';return {' + methods + '}',
)({ getInstance: () => db })
const store = new m.DiaryStore(),
  noop = () => {},
  pw = 'secretpass'
async function restore(path, skip = false, password = pw, options) {
  const fd = fs.openSync(path, 'r')
  try {
    return await m.mergeFile(fd, store, path.endsWith('.zip'), password, noop, skip, options)
  } finally {
    fs.closeSync(fd)
  }
}
const count = (t) => sql.prepare('select count(*) as n from ' + t).get().n
const clear = () =>
  sql.exec(
    'delete from diary;delete from diary_history;delete from diary_incoming;delete from daily_weather;delete from diary_images;delete from diary_reviews;delete from private_diary;delete from notes;delete from notebooks',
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
          observation: {
            day: '2025-01-01',
            captured: 1735689600000,
            place: '杭州',
            summary: '晴',
            source: '手动',
          },
        }),
      )
      await stream.writeText('END')
    } finally {
      stream.close()
    }
  } finally {
    fs.closeSync(fd)
  }
  const legacyImage = crypto.randomBytes(192 * 1024 + 13)
  const html =
    '<!doctype html><title>PDCA 日记</title><body><small>2025-01-01 · 1 天</small>' +
    '<article><h2>2025-01-01</h2><small></small><h3>P · 计划</h3><p>次年计划</p>' +
    '<h3>D · 执行</h3><p>—</p><img src="data:image/jpeg;base64,' +
    legacyImage.toString('base64') +
    '">' +
    '<h3>C · 检查</h3><p>—</p><h3>A · 改进</h3><p>—</p></article></body></html>'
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
  return { path, zipped, legacyImage }
}

async function test() {
  await m.migrateDiary(db)
  sql.exec(`ALTER TABLE notes ADD COLUMN book_id TEXT DEFAULT 'default';
ALTER TABLE notes ADD COLUMN note_uuid TEXT;
CREATE UNIQUE INDEX note_uuid_idx ON notes(note_uuid);
CREATE TABLE notebooks(id TEXT PRIMARY KEY,name TEXT,salt TEXT,proof TEXT);
CREATE TABLE private_removed(stamp TEXT PRIMARY KEY);
CREATE TABLE private_diary(stamp TEXT PRIMARY KEY,salt TEXT,encrypted TEXT);
CREATE TABLE diary_images(name TEXT,part INTEGER,data BLOB,PRIMARY KEY(name,part));
INSERT INTO private_diary VALUES ('key','local','proof'),('2025-01-01','','encrypted');
INSERT INTO notebooks VALUES ('default','默认','',''),('private','lock','salt','proof');
INSERT INTO notes (title,content,created_at,updated_at,book_id,note_uuid,deleted_at) VALUES
('a','Body',1,1,'default','1',0),('','locked',2,2,'private','2',0),('deleted','bin',1,1,'default','3',100);
INSERT INTO diary_reviews VALUES ('week','2024-12-30','','testreview','','',0);
INSERT INTO diary(day,plan,action,review,improve,weather,journal,photos,is_scored) VALUES
('2025-01-01','','hello','','','sunny','A<&>😀','["4_a","1_b","7_c"]',1),
('2025-01-02','','','','','','','[]',0);
UPDATE diary SET positives='及时沟通', negatives='准备不足', lessons='提前检查', mood='愉快', tags='["散步","书"]',favorite=1,improve='明天读书' WHERE day='2025-01-01';
INSERT INTO diary(day,plan,action,review,improve,weather,manual_plan) VALUES
('2025-01-03','','','','','',1);
INSERT INTO daily_weather(day,captured,latitude,longitude,place,summary,source,offset_minutes,observed,temperature,status)
VALUES ('2025-01-01',1735689600000,31.12,121.45,'上海','晴','系统',480,1735689500000,12.5,'ok')`)
  const images = [
    crypto.randomBytes(192 * 1024),
    crypto.randomBytes(192 * 1024 * 3 + 3),
    crypto.randomBytes(300),
  ]
  for (const [idx, name] of ['4_a', '1_b', '7_c'].entries()) {
    const img = images[idx]
    for (let i = 0; i * 196608 < img.length; i++)
      sql
        .prepare('insert into diary_images values(?,?,?)')
        .run(name, i, img.slice(i * 196608, (i + 1) * 196608))
  }
  const oldName = '2_' + crypto.randomUUID()
  const oldImage = tmp + '/' + oldName
  const migrated = crypto.randomBytes(196608 * 2 + 65)
  fs.writeFileSync(oldImage, migrated)
  sql.prepare('INSERT INTO diary_images VALUES(?,3,?)').run(oldName, Buffer.from([1]))
  const readFile = fileIo.read
  fileIo.read = () => 0
  await assert.rejects(m.migratePhotos(ctx), /Incomplete read/)
  assert(fs.existsSync(oldImage))
  fileIo.read = readFile
  await m.migratePhotos(ctx)
  assert(!fs.existsSync(oldImage))
  assert.deepEqual(Buffer.from(await m.photoBuffer(oldName)), migrated)
  sql.prepare("UPDATE diary_images SET data=x'01' WHERE name=? AND part=1").run(oldName)
  await assert.rejects(m.photoBuffer(oldName), /Incomplete photo/)
  sql.prepare('DELETE FROM diary_images WHERE name=?').run(oldName)
  const zipped = tmp + '/book.zip',
    backup = tmp + '/book.pdca'
  target = zipped
  console.log(await m.exportDiary(ctx, store, '', noop))
  const contents = unzipSync(fs.readFileSync(zipped))
  const manifest = JSON.parse(strFromU8(contents['manifest.json']))
  assert.equal(manifest.version, 2)
  assert.equal(manifest.days.length, 3)
  const day = JSON.parse(strFromU8(contents['diary/2025-01-01.json']))
  assert(day.entry.photos[0].startsWith('images/2025-01-01-4-'))
  assert.deepEqual(Buffer.from(contents[day.entry.photos[0]]), images[0])
  const html = strFromU8(contents['index.html'])
  assert(html.includes('08:00 UTC+08:00'))
  assert(html.includes(day.entry.photos[0]))
  const headings = ['随笔', '好的地方', '坏的地方', '经验', 'P · 计划'].map(label => html.indexOf('<h3>' + label))
  assert(headings.every((v, i) => v >= 0 && (!i || v > headings[i - 1])))
  assert(!html.includes('data:image/'))
  assert(!html.includes('locked'))
  const single = tmp + '/single.zip'
  target = single
  await m.exportDiary(ctx, store, '2025-01-02', noop)
  target = backup
  taskScans = 0
  console.log(await m.saveBackup(ctx, store, pw, noop))
  assert.equal(taskScans, 1)
  if (process.env.PDCA_HARMONY_OUT) {
    const dir = process.env.PDCA_HARMONY_OUT
    fs.copyFileSync(zipped, dir + '/harmony.zip')
    const salt = crypto.randomBytes(32)
    const key = await m.deriveKey('迁移密码😀1234', salt)
    sql.exec('SAVEPOINT bridge')
    try {
      sql.prepare("UPDATE notebooks SET salt=?, proof=? WHERE id='private'")
        .run(salt.toString('base64'), await m.seal(key, 'private', 'notebook'))
      sql.prepare("UPDATE notes SET content=? WHERE note_uuid='2'")
        .run(await m.seal(key, 'private/2', JSON.stringify(['标题', '锁定笔记'])))
      sql.prepare("UPDATE private_diary SET salt=?, encrypted=? WHERE stamp='key'")
        .run(salt.toString('base64'), await m.seal(key, 'private-diary/key', 'PDCA private diary'))
      sql.prepare("UPDATE private_diary SET encrypted=? WHERE stamp='2025-01-01'")
        .run(await m.seal(key, 'private-diary/2025-01-01', '隐私日记'))
      target = dir + '/harmony.pdca'
      await m.saveBackup(ctx, store, pw, noop)
    } finally {
      target = backup
      sql.exec('ROLLBACK TO bridge; RELEASE bridge')
      key.clearMem()
    }
  }
  const bytes = fs.readFileSync(backup)
  assert(!bytes.includes(Buffer.from('testreview')))
  await assert.rejects(m.saveBackup(ctx, store, pw, noop), /Target exists/)
  assert.deepEqual(fs.readFileSync(backup), bytes)
  corrupt = true
  target = tmp + '/corrupt.zip'
  await assert.rejects(m.exportDiary(ctx, store, '', noop), /Verification/)
  corrupt = false
  clear()
  const fillPlan = new m.RestoreOptions()
  fillPlan.fillFields = true
  await store.ensureDay('2025-01-02')
  sql.exec("UPDATE diary SET journal='保留本地随笔'")
  await restore(single)
  assert.equal((await store.read('2025-01-02')).fields[0], '')
  await restore(single, false, pw, fillPlan)
  const patched = await store.read('2025-01-02')
  assert.equal(patched.fields[0], '明天读书')
  assert.equal(patched.fields[4], '保留本地随笔')
  assert.equal(patched.manualPlan, false)
  sql.exec("UPDATE diary SET manual_plan=1,plan_snapshot=''")
  await restore(single, false, pw, fillPlan)
  assert.equal((await store.read('2025-01-02')).fields[0], '')
  clear()
  await restore(single)
  assert.equal((await store.read('2025-01-02')).fields[0], '明天读书')
  assert.equal((await store.read('2025-01-02')).manualPlan, false)
  assert.equal(count('diary'), 1)
  await store.ensureDay('2025-01-01')
  assert.equal((await store.read('2025-01-02')).fields[0], '明天读书')
  sql.exec("UPDATE diary SET improve='新计划' WHERE day='2025-01-01'")
  assert.equal((await store.read('2025-01-02')).fields[0], '新计划')
  sql.exec("UPDATE diary SET improve='' WHERE day='2025-01-01'")
  assert.equal((await store.read('2025-01-02')).fields[0], '')
  clear()
  for (const d of ['2024-12-31','2025-01-01','2025-01-02']) await store.ensureDay(d)
  sql.exec("UPDATE diary SET manual_plan=1,plan='- [>] 交报告 〔延期1次〕 〔延期至 2025-01-02〕' WHERE day='2024-12-31'")
  sql.exec("UPDATE diary SET improve='读书' WHERE day='2025-01-01'")
  const plan = '读书\n- [ ] 交报告 〔延期1次〕'
  assert.equal((await store.read('2025-01-02')).fields[0], plan)
  target = tmp + '/month.zip'
  taskScans = 0
  await m.exportDiary(ctx, store, '2025-01', noop)
  assert.equal(taskScans, 1)
  assert(strFromU8(unzipSync(fs.readFileSync(target))['index.html']).includes('来自前一天的改进和延期事项'))
  clear()
  await restore(target)
  await restore(target)
  assert.equal((await store.read('2025-01-02')).fields[0], plan)
  assert.equal(count('diary_incoming'), 1)
  sql.exec("UPDATE diary SET improve='跑步' WHERE day='2025-01-01'")
  assert.equal((await store.read('2025-01-02')).fields[0], plan.replace('读书','跑步'))
  await store.ensureDay('2024-12-31')
  sql.exec("UPDATE diary SET manual_plan=1 WHERE day='2024-12-31'")
  assert.equal((await store.read('2025-01-02')).fields[0], '跑步')
  clear()
  const longText = '日记'.repeat(400000)
  await store.ensureDay('2025-02-01')
  sql.prepare("UPDATE diary SET journal=? WHERE day='2025-02-01'").run(longText)
  target = tmp + '/repeated.zip'
  await m.exportDiary(ctx, store, '2025-02', noop)
  clear()
  await restore(target)
  assert.equal((await store.read('2025-02-01')).fields[4], longText)
  target = tmp + '/long.pdca'
  await m.saveBackup(ctx, store, pw, noop)
  clear()
  await restore(target)
  assert.equal((await store.read('2025-02-01')).fields[4], longText)
  clear()
  if (process.env.PDCA_ANDROID_IN) {
    const dir = process.env.PDCA_ANDROID_IN
    const original = unzipSync(fs.readFileSync(dir + '/harmony.zip'))
    const photos = JSON.parse(strFromU8(original['diary/2025-01-01.json'])).entry.photos
    for (const ext of ['zip', 'pdca']) {
      await restore(dir + '/android.' + ext)
      const entry = await store.read('2025-01-01')
      assert.equal(entry.fields[4], 'A<&>😀')
      assert.deepEqual(entry.fields.slice(5), ['及时沟通', '准备不足', '安卓经验'])
      assert(entry.scored && entry.score === 0)
      assert.equal((await store.read('2025-01-02')).fields[0], '明天读书')
      assert.equal((await store.observation(entry.day)).temperature, 12.5)
      for (const [i, name] of entry.photos.entries())
        assert.deepEqual(Buffer.from(await m.photoBuffer(name)), Buffer.from(original[photos[i]]))
      if (ext === 'pdca') {
        assert.equal(count('private_diary'), 2)
        assert.equal(count('notes'), 2)
        assert.equal(count('diary_reviews'), 1)
        const salt = sql.prepare("SELECT salt FROM notebooks WHERE id='private'").get().salt
        const key = await m.deriveKey('迁移密码😀1234', Buffer.from(salt, 'base64'))
        const note = sql.prepare("SELECT content FROM notes WHERE note_uuid='2'").get()
        const row = sql.prepare("SELECT encrypted FROM private_diary WHERE stamp='2025-01-01'").get()
        assert.deepEqual(JSON.parse(await m.unseal(key, 'private/2', note.content)), ['标题', '安卓笔记'])
        assert.equal(await m.unseal(key, 'private-diary/2025-01-01', row.encrypted), '安卓隐私')
        key.clearMem()
      }
      clear()
    }
    console.log('Android ZIP and PDCA restored successfully')
  }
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
    const report = await restore(path)
    assert.match(report, /图片新增 3 张，跳过 0 张/)
    if (path === backup) {
      assert.match(report, /复盘新增 1 篇，保留本地 0 篇/)
      assert.match(report, /笔记新增 2 篇，保留本地 0 篇/)
    }
    let entry = await store.read('2025-01-01')
    assert(entry.scored)
    assert.equal(entry.score, 0)
    assert(!(await store.read('2025-01-02')).scored)
    assert.equal(entry.fields[4], 'A<&>😀')
    assert.equal(entry.mood, '愉快')
    assert.equal(entry.favorite, true)
    assert.deepEqual(entry.tags, ['散步', '书'])
    const observed = await store.observation(entry.day)
    assert.equal(observed.offsetMinutes, 480)
    assert.equal(observed.observed, 1735689500000)
    assert.equal(observed.temperature, 12.5)
    assert.equal(observed.status, 'ok')
    const inherited = await store.read('2025-01-02')
    assert.equal(inherited.manualPlan, false)
    assert.equal(inherited.fields[0], '明天读书')
    assert.equal((await store.read('2025-01-03')).manualPlan, true)
    sql.exec(
      "UPDATE diary SET improve='调整后' WHERE day='2025-01-01';UPDATE diary SET improve='不应继承' WHERE day='2025-01-02'",
    )
    assert.equal((await store.read('2025-01-02')).fields[0], '调整后')
    assert.equal((await store.read('2025-01-03')).fields[0], '')
    for (const [idx, sec] of [4, 1, 7].entries())
      assert.deepEqual(
        Buffer.from(await m.photoBuffer(entry.photos.find((n) => n.startsWith(sec + '_')))),
        images[idx],
      )
    sql.exec(
      "UPDATE diary SET action='本地修改' WHERE day='2025-01-01'; UPDATE diary_reviews SET action='本地复盘'",
    )
    const repeated = await restore(path)
    assert.match(repeated, /图片新增 0 张，跳过 3 张/)
    if (path === backup) {
      assert.match(repeated, /复盘新增 0 篇，保留本地 1 篇/)
      assert.match(repeated, /笔记新增 0 篇，保留本地 2 篇/)
    }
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
  // 预览不得落盘。默认恢复保留本地和删除标记，天气独立补入。
  for (const path of [zipped, backup]) {
    clear()
    sql.exec(`INSERT INTO diary(day,plan,action,review,improve,weather,journal,manual_plan,removed)
      VALUES ('2025-01-01','','','','','','本地随笔',1,0), ('2025-01-02','','','','','','',1,1)`)
    const source = new m.ArchiveSource(path, path === zipped)
    const opts = new m.RestoreOptions()
    opts.preview = true
    const preview = await source.read(store, pw, noop, false, opts)
    assert.match(preview, /已删除 1 天/)
    for (const table of ['daily_weather', 'diary_images', 'notes', 'diary_reviews', 'private_diary'])
      assert.equal(count(table), 0)
    assert.equal(count('diary'), 2)
    opts.preview = false
    await source.read(store, pw, noop, false, opts)
    assert.equal((await store.read('2025-01-01')).scored, false)
    assert.equal((await store.read('2025-01-02')).removed, true)
    assert.equal((await store.observation('2025-01-01')).summary, '晴')
    assert.equal(count('diary_images'), 0)
    sql.exec(
      "UPDATE daily_weather SET summary='雪',source='手动',temperature=NULL, status='manual';UPDATE diary SET weather='雪' WHERE day='2025-01-01'",
    )
    // 同栏目里已有相同原图，也有一张仅保存在本地的图片；另一个栏目使用同一张图。
    sql.exec(`UPDATE diary SET photos='["4_same","4_local","1_different","0_other"]' WHERE day='2025-01-01'`)
    const insert = sql.prepare('INSERT INTO diary_images VALUES(?,0,?)')
    insert.run('4_same', images[0])
    insert.run('4_local', Buffer.from([1, 2, 3]))
    insert.run('1_different', Buffer.from([10]))
    insert.run('0_other', images[2])
    opts.restoreRemoved = opts.fillScore = opts.fillFields = opts.fillPhotos = true
    await source.read(store, pw, noop, false, opts)
    const local = await store.read('2025-01-01')
    assert.equal(local.fields[4], '本地随笔')
    assert.equal(local.fields[1], 'hello')
    assert.equal(local.manualPlan, true)
    assert.equal(local.photos.length, 6)
    assert.deepEqual(local.photos.slice(0, 4), ['4_same', '4_local', '1_different', '0_other'])
    assert.equal(local.photos.filter((n) => n.startsWith('4_')).length, 2)
    assert.equal(local.photos.filter((n) => n.startsWith('1_')).length, 2)
    assert.equal(local.photos.filter((n) => n.startsWith('7_')).length, 1)
    assert.equal(local.scored, true)
    assert.equal(local.score, 0)
    assert.equal(local.weather, '雪')
    assert.equal((await store.observation(local.day)).summary, '雪')
    assert.equal((await store.read('2025-01-02')).removed, false)
    await source.read(store, pw, noop, false, opts)
    assert.equal(count('diary_images'), 9)
  }
  clear()
  sql.exec("INSERT INTO private_removed VALUES ('2025-01-01')")
  const allowOrdinary = new m.RestoreOptions()
  allowOrdinary.restoreRemoved = true
  await restore(backup, false, pw, allowOrdinary)
  assert.equal(count('private_diary'), 1)
  sql.exec('DELETE FROM private_removed')
  await restore(backup)
  assert.equal(count('private_diary'), 2)
  for (const path of [zipped, backup]) {
    clear()
    await store.ensureDay('2025-01-01')
    sql.exec(`UPDATE diary SET journal='保留随笔',tags='["本地","书"]'`)
    await restore(path)
    assert.equal((await store.read('2025-01-01')).mood, '')
    const metadata = new m.RestoreOptions()
    metadata.fillMetadata = true
    const history = new m.DiaryHistory()
    sql.exec("CREATE TRIGGER deny_history BEFORE INSERT ON diary_history BEGIN SELECT RAISE(ABORT,'full'); END")
    await assert.rejects(restore(path, false, pw, metadata))
    assert.equal((await store.read('2025-01-01')).favorite, false)
    sql.exec('DROP TRIGGER deny_history')
    await restore(path, false, pw, metadata)
    await restore(path, false, pw, metadata)
    const merged = await store.read('2025-01-01')
    assert.deepEqual(merged.tags, ['本地','书','散步'])
    assert.equal(merged.favorite, true)
    assert.equal(merged.mood, '愉快')
    assert.equal(merged.fields[4], '保留随笔')
    const revisions = await history.list(merged.day, false)
    assert.equal(revisions.length, 1)
    await history.restore(revisions[0])
    assert.deepEqual((await store.read(merged.day)).tags, ['本地','书'])
    sql.exec("UPDATE diary SET mood='平静' WHERE day='2025-01-01'")
    await restore(path, false, pw, metadata)
    assert.equal((await store.read(merged.day)).mood, '平静')
  }
  const replaced = tmp + '/replaced.zip'
  fs.copyFileSync(zipped, replaced)
  const selected = new m.ArchiveSource(replaced, true)
  const opts = new m.RestoreOptions()
  opts.preview = true
  await selected.read(store, pw, noop, false, opts)
  const legacy = await legacyArchives()
  if (process.env.PDCA_HARMONY_OUT) {
    fs.copyFileSync(legacy.zipped, process.env.PDCA_HARMONY_OUT + '/legacy.zip')
    fs.writeFileSync(process.env.PDCA_HARMONY_OUT + '/legacy.image', legacy.legacyImage)
  }
  fs.copyFileSync(legacy.zipped, replaced)
  opts.preview = false
  await assert.rejects(selected.read(store, pw, noop, false, opts), /Archive changed/)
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
  for (const path of [legacy.path, legacy.zipped]) {
    clear()
    console.log('legacy', await restore(path))
    assert.equal((await store.read('2025-01-01')).fields[0], '次年计划')
    assert.equal((await store.read('2025-01-01')).scored, false)
    if (path === legacy.path) {
      assert.equal((await store.observation('2025-01-01')).status, 'legacy')
    } else {
      const entry = await store.read('2025-01-01')
      assert.deepEqual(Buffer.from(await m.photoBuffer(entry.photos[0])), legacy.legacyImage)
    }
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
  // 检查预览以及损坏导入都不会错误标记本地有新变更。
  const check = new m.RestoreOptions()
  check.preview = true
  await restore(backup, false, pw, check)
  await assert.rejects(restore(tmp + '/damaged.pdca', true))
  assert.equal((await m.autoStatus()).pending, false)
  const current = tmp + '/' + autos[0]
  const original = fs.readFileSync(current)
  const firstStatus = await m.autoStatus()
  assert(firstStatus.saved > 0)
  assert.equal(firstStatus.pending, false)
  await m.runAutoBackup(ctx, store)
  assert.deepEqual(fs.readFileSync(current), original)
  sql.exec("UPDATE diary SET plan='同日修改' WHERE day='2025-01-01'")
  assert.equal((await m.autoStatus()).pending, true)
  const sync = fileIo.fsync
  fileIo.fsync = (fd) => {
    sync(fd)
    sql.exec("UPDATE diary SET journal='写入期间编辑' WHERE day='2025-01-01'")
  }
  await m.runAutoBackup(ctx, store)
  fileIo.fsync = sync
  assert.deepEqual(fs.readFileSync(current), original)
  assert.equal((await m.autoStatus()).pending, true)
  let collisions = 0
  fileIo.fsync = (fd) => {
    sync(fd)
    if (!collisions++) sql.exec("UPDATE diary SET journal='仅一次并发编辑' WHERE day='2025-01-01'")
  }
  await m.runAutoBackup(ctx, store)
  fileIo.fsync = sync
  assert.equal((await m.autoStatus()).pending, false)
  const retried = fs.readFileSync(current)
  assert.notDeepEqual(retried, original)
  sql.exec("DELETE FROM diary WHERE day='2025-01-01'")
  const retrySource = m.localSource(ctx, autos[0])
  await m.restoreLocal(retrySource, store, noop, false, check)
  await m.restoreLocal(retrySource, store, noop, false, new m.RestoreOptions())
  assert.equal((await store.read('2025-01-01')).fields[4], '仅一次并发编辑')
  sql.exec("UPDATE diary SET journal='再次编辑' WHERE day='2025-01-01'")
  const rename = fileIo.rename
  fileIo.rename = () => {
    throw Error('rename interrupted')
  }
  await assert.rejects(m.runAutoBackup(ctx, store), /interrupted/)
  assert.deepEqual(fs.readFileSync(current), retried)
  assert.equal((await m.autoStatus()).pending, true)
  fileIo.rename = rename
  corrupt = true
  await assert.rejects(m.runAutoBackup(ctx, store), /Verification/)
  corrupt = false
  assert.deepEqual(fs.readFileSync(current), retried)
  await m.runAutoBackup(ctx, store)
  assert.notDeepEqual(fs.readFileSync(current), original)
  assert.equal((await m.autoStatus()).pending, false)
  assert.equal((await m.localBackups(ctx)).length, 7)
  await m.setAutoEnabled(false)
  clear()
  const source = m.localSource(ctx, autos[0])
  const options = new m.RestoreOptions()
  options.preview = true
  assert.match(await m.restoreLocal(source, store, noop, false, options), /检查通过/)
  assert.equal(count('diary'), 0)
  options.preview = false
  console.log(await m.restoreLocal(source, store, noop, false, options))
  assert.equal((await store.read('2025-01-01')).fields[0], '同日修改')
  assert.equal((await store.read('2025-01-01')).fields[4], '再次编辑')
  // 可选大包测试，独立原图超过 96 MiB，验证原先的整篇缓存上限已解除。
  if (process.env.ARCHIVE_STRESS === '1') {
    sql.exec('DELETE FROM diary_images')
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
    console.log('96+ MiB standalone image OK')
  }
  console.log('archive simulation OK')
}
test().finally(() => {
  sql.close()
  fs.rmSync(tmp, { recursive: true, force: true })
})
