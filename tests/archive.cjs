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
  ...'JpegMetadata ArchiveZip ArchiveOutput BackupStream DiaryBackup AutoBackup PrivateBackup NotebookBackup ReviewBackup DiaryMerge DiaryExport DiaryZipImport'
    .split(' ')
    .map((f) => 'utils/' + f),
]
  .map(source)
  .join('\n')
const methods =
  'deriveKey,seal,unseal,BackupStream,migrateDiary,DiaryStore,DiaryHistory,JpegMetadata,DiaryExportOptions,exportDiary,saveBackup,ArchiveSource,RestoreOptions,localSource,autoStatus,saveSafetyBackup,autoEnabled,localBackupLabel,extendedRetention,setExtendedRetention,mergeFile,localBackups,setAutoEnabled,runAutoBackup,restoreLocal,photoBuffer,migratePhotos,dayKey'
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
  const sample = {
    v: 1,
    attachments: [{ index: 0, id: 'c-note' }],
    template: {
      id: 'daily',
      name: '日常',
      version: 1,
      items: [
        { id: '4', title: '随笔', kind: 'text' },
        { id: 'c-energy', title: '精力', kind: 'number', unit: '分', stats: true },
        { id: 'c-note', title: '<感想>', kind: 'text' },
      ],
    },
    values: [
      { id: 'c-energy', text: '0' },
      { id: 'c-note', text: '<script>随想 & 🌟</script>' },
    ],
  }
  const cardText = '0\n<script>随想 & 🌟</script>'
  sql
    .prepare("UPDATE diary SET cards=?, card_text=? WHERE day='2025-01-01'")
    .run(JSON.stringify(sample), cardText)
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
  assert.deepEqual(JSON.parse(day.entry.cards),sample)
  assert.equal(day.entry.card_text,undefined)
  assert(day.entry.photos[0].startsWith('images/2025-01-01-4-'))
  assert.deepEqual(Buffer.from(contents[day.entry.photos[0]]), images[0])
  const html = strFromU8(contents['index.html'])
  assert(html.includes('08:00 UTC+08:00'))
  assert(html.includes('0 分'))
  assert(html.includes('&lt;感想&gt;'))
  assert(html.includes('&lt;script&gt;随想 &amp; 🌟&lt;/script&gt;'))
  assert(!html.includes('<script>'))
  assert(html.includes(day.entry.photos[0]))
  const headings = ['随笔', '好的地方', '坏的地方', '经验', 'P · 计划'].map(label => html.indexOf('<h3>' + label))
  assert(headings.every((v, i) => v >= 0 && (!i || v > headings[i - 1])))
  assert(!html.includes('data:image/'))
  assert(!html.includes('locked'))
  // 阅读页、结构化正文、照片路径均须遵守本次导出范围，不能通过次日 P 泄露 A。
  target = tmp + '/filtered.zip'
  const basic = new m.DiaryExportOptions()
  basic.location = basic.mood = basic.tags = basic.favorite = basic.score = basic.cards = false
  basic.sections[3] = basic.sections[4] = false
  await m.exportDiary(ctx, store, '', noop, undefined, basic)
  const filtered = unzipSync(fs.readFileSync(target))
  const filteredText = Object.entries(filtered)
    .filter(([name]) => !name.startsWith('images/'))
    .map(([, data]) => strFromU8(data))
    .join('\n')
  for (const secret of [
    '明天读书',
    '上海',
    '31.12',
    '121.45',
    'A<&>',
    '愉快',
    '散步',
    '随想',
    '每日分数',
    '★ 收藏',
  ]) {
    assert(!filteredText.includes(secret), secret)
  }
  assert(filteredText.includes('晴'))
  assert(!Object.keys(filtered).some((name) => name.startsWith('images/2025-01-01-4-')))
  assert.equal(Object.keys(filtered).filter((name) => name.startsWith('images/')).length, 2)
  const filteredEntry = JSON.parse(strFromU8(filtered['diary/2025-01-01.json'])).entry
  assert.equal(filteredEntry.cards, '')
  assert.equal(filteredEntry.scored, false)
  assert.equal(filteredEntry.favorite, false)
  target = tmp + '/text-only.zip'
  const textOnly = new m.DiaryExportOptions()
  textOnly.photos = textOnly.weather = textOnly.sections[0] = textOnly.sections[4] = false
  await m.exportDiary(ctx, store, '', noop, undefined, textOnly)
  const textZip = unzipSync(fs.readFileSync(target))
  assert(!Object.keys(textZip).some((name) => name.startsWith('images/')))
  const textDay = JSON.parse(strFromU8(textZip['diary/2025-01-01.json']))
  assert.equal(textDay.entry.weather, '')
  assert.equal(textDay.observation, null)
  assert.deepEqual(textDay.entry.photos, [])
  assert(!JSON.parse(textDay.entry.cards).template.items.some((item) => item.id === '4'))
  assert.deepEqual(JSON.parse(textDay.entry.cards).values, sample.values)
  assert.deepEqual(JSON.parse(textDay.entry.cards).attachments, [])
  const pictures = new m.DiaryExportOptions()
  pictures.sections[4] = false
  target = tmp + '/custom-view.zip'
  await m.exportDiary(ctx, store, '2025-01-01', noop, undefined, pictures)
  const custom = unzipSync(fs.readFileSync(target))
  const customEntry = JSON.parse(strFromU8(custom['diary/2025-01-01.json'])).entry
  assert.deepEqual(JSON.parse(customEntry.cards).attachments, sample.attachments)
  assert.deepEqual(Buffer.from(custom[customEntry.photos[0]]), images[0])
  const page = strFromU8(custom['index.html'])
  assert.equal(page.split(customEntry.photos[0]).length, 2)
  assert(page.includes('alt="卡片图片"'))
  assert(!page.includes('<h3>随笔'))
  pictures.sections[4] = true
  pictures.cards = false
  target = tmp + '/no-custom.zip'
  await m.exportDiary(ctx, store, '2025-01-01', noop, undefined, pictures)
  const noCustom = unzipSync(fs.readFileSync(target))
  assert(!Object.keys(noCustom).some((name) => name.startsWith('images/2025-01-01-4-')))
  // 缺图和过滤使绑定从第 3 张前移至第 1 张。
  sql.exec('SAVEPOINT missing')
  try {
    const moved = structuredClone(sample)
    moved.attachments[0].index = 2
    sql
      .prepare("UPDATE diary SET photos=?, cards=? WHERE day='2025-01-01'")
      .run(JSON.stringify(['4_gone', '1_b', '4_a', '7_c']), JSON.stringify(moved))
    pictures.cards = true
    pictures.sections[1] = false
    target = tmp + '/missing.zip'
    await m.exportDiary(ctx, store, '2025-01-01', noop, undefined, pictures)
    const result = unzipSync(fs.readFileSync(target))
    const parsed = JSON.parse(strFromU8(result['diary/2025-01-01.json']))
    assert.equal(parsed.missing, 1)
    assert.deepEqual(JSON.parse(parsed.entry.cards).attachments, sample.attachments)
    assert.deepEqual(Buffer.from(result[parsed.entry.photos[0]]), images[0])
  } finally {
    sql.exec('ROLLBACK TO missing; RELEASE missing')
  }
  assert.equal(JSON.parse(strFromU8(textZip['diary/2025-01-02.json'])).entry.fields[0], '')
  // 纯灰色 1×1 JPEG。三个最大长度的段使下一段的 FF 和 E1 恰好分属两行图片块。
  const plainJpeg = Buffer.from(
    '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/wAALCAABAAEBAREA/8QAFAABAAAAAAAAAAAAAAAAAAAAAP/EABQQAQAAAAAAAAAAAAAAAAAAAAD/2gAIAQEAAD8AP//Z',
    'base64',
  )
  const segment = (marker, payload) => {
    const prefix = Buffer.from([255, marker, 0, 0])
    prefix.writeUInt16BE(2 + payload.length, 2)
    return Buffer.concat([prefix, payload])
  }
  const privateJpeg = Buffer.concat([
    plainJpeg.subarray(0, 2),
    ...[0xe1, 0xed, 0xfe].map((type) => segment(type, Buffer.alloc(65533, 42))),
    segment(0xe1, Buffer.from('Exif\x00\x00GPS private location')),
    segment(0xed, Buffer.from('private caption')),
    segment(0xfe, Buffer.from('private comment')),
    plainJpeg.subarray(2),
  ])
  const cleaner = new m.JpegMetadata()
  const pieces = []
  for (let i = 0; i < plainJpeg.length; i++) pieces.push(cleaner.push(plainJpeg.subarray(i, i + 1)))
  cleaner.finish()
  assert.deepEqual(Buffer.concat(pieces), plainJpeg)
  sql.exec('SAVEPOINT exif')
  try {
    sql.exec(`UPDATE diary SET photos='["4_jpeg"]' WHERE day='2025-01-01'`)
    const photo = sql.prepare("INSERT INTO diary_images VALUES ('4_jpeg',?,?)")
    const exif = new m.DiaryExportOptions()
    assert.equal(exif.stripExif, false)
    exif.stripExif = true
    const damaged = [
      Buffer.from([137, 80, 78, 71]),
      privateJpeg.subarray(0, -1),
      Buffer.from([255, 216, 255, 225, 0, 1]),
      Buffer.concat([plainJpeg, Buffer.from('hidden')]),
    ]
    for (const [i, contents] of [privateJpeg, ...damaged].entries()) {
      sql.exec("DELETE FROM diary_images WHERE name='4_jpeg'")
      for (let part = 0; part * 196608 < contents.length; part++)
        photo.run(part, contents.subarray(part * 196608, (part + 1) * 196608))
      target = tmp + '/jpeg-' + i + '.zip'
      const exporting = m.exportDiary(ctx, store, '2025-01-01', noop, undefined, exif)
      if (i === 0) {
        await exporting
        const jpegZip = unzipSync(fs.readFileSync(target))
        const jpegDay = JSON.parse(strFromU8(jpegZip['diary/2025-01-01.json']))
        assert.deepEqual(Buffer.from(jpegZip[jpegDay.entry.photos[0]]), plainJpeg)
        assert.deepEqual(Buffer.from(await m.photoBuffer('4_jpeg')), privateJpeg)
      } else {
        await assert.rejects(exporting, /Unsupported EXIF/)
        assert.equal(fs.statSync(target).size, 0)
      }
    }
  } finally {
    sql.exec('ROLLBACK TO exif; RELEASE exif')
  }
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
      sql.exec("INSERT INTO diary_reviews VALUES ('quarter','2025-04-01','','','','季度改进',0)")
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
  // 只有卡片的本地日记也是有效记录，不能用导入内容替换其模板。
  for (const path of [zipped, backup]) {
    clear()
    await store.ensureDay('2025-01-01')
    const localCards = JSON.stringify({...sample,attachments:[]}).replace('日常', '本地快照')
    sql.prepare("UPDATE diary SET cards=?,card_text=? WHERE day='2025-01-01'").run(localCards, cardText)
    await restore(path)
    assert.equal((await store.read('2025-01-01')).cards, localCards)
    assert.equal((await store.read('2025-01-01')).fields[4], '')
    const fill = new m.RestoreOptions()
    fill.fillPhotos = fill.fillFields = true
    await restore(path,false,pw,fill)
    const kept = await store.read('2025-01-01')
    assert.equal(kept.cards,localCards)
    assert(!kept.photos.some(name=>name.startsWith('4_')))
    assert.equal(count('diary_images'),5)
  }
  clear()
  const invalidArchive = tmp + '/invalid-cards.pdca'
  const badFd = fs.openSync(invalidArchive, 'wx')
  try {
    const stream = await m.BackupStream.open(badFd, pw, true)
    try {
      await stream.writeText('2')
      for (const day of ['2024-04-01', '2024-04-02']) {
        const entry = await store.read(day)
        entry.cards = day.endsWith('01') ? JSON.stringify({...sample,attachments:[]}) : JSON.stringify(sample)
        await stream.writeText(JSON.stringify({ entry, observation: null }))
      }
      await stream.writeText('END')
    } finally {
      stream.close()
    }
  } finally {
    fs.closeSync(badFd)
  }
  await assert.rejects(restore(invalidArchive), /Invalid card snapshot/)
  assert.equal(count('diary'), 0)
  const selection = new m.RestoreOptions()
  selection.startDay = selection.endDay = '2025-01-02'
  selection.reviews = selection.notebooks = false
  const conflictingKeys = "insert into private_diary values('key','other','proof');insert into notebooks values('private','lock','new','proof')"
  for (const path of [zipped, backup]) {
    clear()
    sql.exec(conflictingKeys)
    await restore(path, false, pw, selection)
    assert.equal(count('diary'), 1)
    assert.equal((await store.read('2025-01-02')).fields[0], '明天读书')
    assert.equal(count('private_diary'), 1)
    for (const table of ['diary_images', 'daily_weather', 'notes', 'diary_reviews']) assert.equal(count(table), 0)
  }
  clear()
  selection.diaries = false
  selection.startDay = ''
  selection.endDay = '2025-01-01'
  await restore(backup, false, pw, selection)
  assert.equal(count('private_diary'), 2)
  for (const table of ['diary', 'diary_images', 'daily_weather', 'notes', 'diary_reviews']) assert.equal(count(table), 0)
  clear()
  sql.exec(conflictingKeys)
  selection.privateDiary = false
  selection.notebooks = selection.reviews = true
  selection.bookName = '默'
  selection.startDay = selection.endDay = '2026-03-15'
  await restore(backup, false, pw, selection)
  assert.equal(count('diary_reviews'), 1)
  assert.equal(count('notes'), 0)
  selection.bookName = '默认'
  selection.startDay = selection.endDay = ''
  await restore(backup, false, pw, selection)
  assert.equal(count('private_diary'), 1)
  assert.equal(count('notes'), 1)
  assert.equal(sql.prepare('select note_uuid from notes').get().note_uuid, '1')
  clear()
  selection.startDay = '2025-02-30'
  await assert.rejects(restore(backup, false, pw, selection), /Invalid restore date/)
  selection.startDay = '2025-03-01'
  selection.endDay = '2025-02-28'
  await assert.rejects(restore(backup, false, pw, selection), /Invalid restore range/)
  selection.startDay = selection.endDay = ''
  selection.reviews = selection.notebooks = false
  await assert.rejects(restore(invalidArchive, false, pw, selection), /Invalid card snapshot/)
  for (const [marker, records, error] of [
    ['REVIEWS1', [{kind: 'month', start: 'bad', fields: [], manual: 0}, 'ENDREVIEWS'], /Invalid review/],
    ['PRIVATE1', [{stamp: 'key', salt: 'a', encrypted: 'b'}, {stamp: '2025-02-30', encrypted: 'x'}, 'ENDPRIVATE'], /Invalid protected entry/],
    ['BOOKS1', [{id: 'x', name: 'excluded', salt: '', proof: ''}, {id: 'n'}, 'NEXT'], /Invalid note/],
  ]) {
    const path = tmp + '/' + marker + '.pdca'
    const fd = fs.openSync(path, 'wx')
    try {
      const stream = await m.BackupStream.open(fd, pw, true)
      try {
        for (const item of ['0', marker, ...records, 'END'])
          await stream.writeText(typeof item === 'string' ? item : JSON.stringify(item))
      } finally {
        stream.close()
      }
    } finally {
      fs.closeSync(fd)
    }
    await assert.rejects(restore(path, false, pw, selection), error)
  }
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
      assert.equal(JSON.parse(entry.cards).template.id,'daily')
      assert.deepEqual(JSON.parse(entry.cards).values, sample.values)
      assert.deepEqual(JSON.parse(entry.cards).attachments, sample.attachments)
      assert.equal(sql.prepare("SELECT card_text FROM diary WHERE day='2025-01-01'").get().card_text,cardText)
      assert(entry.scored && entry.score === 0)
      assert.equal((await store.read('2025-01-02')).fields[0], '明天读书')
      assert.equal((await store.observation(entry.day)).temperature, 12.5)
      for (const [i, name] of entry.photos.entries())
        assert.deepEqual(Buffer.from(await m.photoBuffer(name)), Buffer.from(original[photos[i]]))
      if (ext === 'pdca') {
        assert.equal(count('private_diary'), 2)
        assert.equal(count('notes'), 2)
        assert.equal(count('diary_reviews'), 2)
        assert.equal(sql.prepare("SELECT improve FROM diary_reviews WHERE kind='quarter'").get().improve, '季度改进')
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
    assert.deepEqual(JSON.parse(entry.cards),sample)
    assert.equal(sql.prepare("SELECT card_text FROM diary WHERE day='2025-01-01'").get().card_text, cardText)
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
    const adopted = structuredClone(sample)
    adopted.attachments[0].index = 4
    assert.deepEqual(JSON.parse(local.cards), adopted)
    assert.deepEqual(Buffer.from(await m.photoBuffer(local.photos[4])), images[0])
    assert.equal(local.fields[1], 'hello')
    assert.equal(local.manualPlan, true)
    assert.equal(local.photos.length, 7)
    assert.deepEqual(local.photos.slice(0, 4), ['4_same', '4_local', '1_different', '0_other'])
    assert.equal(local.photos.filter((n) => n.startsWith('4_')).length, 3)
    assert.equal(local.photos.filter((n) => n.startsWith('1_')).length, 2)
    assert.equal(local.photos.filter((n) => n.startsWith('7_')).length, 1)
    assert.equal(local.scored, true)
    assert.equal(local.score, 0)
    assert.equal(local.weather, '雪')
    assert.equal((await store.observation(local.day)).summary, '雪')
    assert.equal((await store.read('2025-01-02')).removed, false)
    await source.read(store, pw, noop, false, opts)
    assert.equal(count('diary_images'), 10)
    const changed = structuredClone(adopted)
    changed.values[0].text = '12'
    sql.prepare("UPDATE diary SET cards=?, card_text=? WHERE day='2025-01-01'").run(JSON.stringify(changed),cardText.replace('0','12'))
    await source.read(store,pw,noop,false,opts)
    assert.deepEqual(JSON.parse((await store.read('2025-01-01')).cards),changed)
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
    assert.equal((await store.read('2025-01-01')).cards, '')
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
  // 自动备份尚未开启时也能创建恢复前快照，不得误打开开关。
  const safety = { filesDir: fs.mkdtempSync(tmp + '/safety-') }
  assert.equal(await m.autoEnabled(), false)
  assert.equal(await m.extendedRetention(), false)
  assert.equal(count('auto_backup'), 0)
  await m.saveSafetyBackup(safety, store, '')
  assert.equal(await m.autoEnabled(), false)
  assert.equal(count('auto_backup'), 1)
  const [first] = await m.localBackups(safety)
  assert.match(first, /^before-restore-\d{13}\.pdca$/)
  assert.match(m.localBackupLabel(first), /恢复前/)
  const originalSafety = fs.readFileSync(safety.filesDir + '/' + first)
  assert(!originalSafety.includes(Buffer.from('次年计划')))
  const archived = m.localSource(safety, first)
  await assert.rejects(
    m.restoreLocal(archived, store, noop, false, new m.RestoreOptions()),
    /Missing preview/,
  )
  const previewSafety = new m.RestoreOptions()
  previewSafety.preview = true
  assert.match(await m.restoreLocal(archived, store, noop, false, previewSafety), /检查通过/)
  assert.throws(() => m.localSource(safety, '../' + first))
  await m.saveSafetyBackup(safety, store, '')
  await m.saveSafetyBackup(safety, store, first)
  const beforeFailure = await m.localBackups(safety)
  assert.equal(beforeFailure.length, 2)
  assert(beforeFailure.includes(first))
  assert.deepEqual(fs.readFileSync(safety.filesDir + '/' + first), originalSafety)
  async function denyPreview(operation) {
    // 第一次读打开用于回读摘要，第二次读取验证可恢复性，此时模拟文件不可读。
    const open = fileIo.open
    let reads = 0
    fileIo.open = (path, mode) => {
      if (mode === fileIo.OpenMode.READ_ONLY && path.endsWith('.tmp') && ++reads === 2)
        throw Error('Preview unavailable')
      return open(path, mode)
    }
    try {
      await assert.rejects(operation(), /Preview unavailable/)
    } finally {
      fileIo.open = open
    }
  }
  await denyPreview(() => m.saveSafetyBackup(safety, store, first))
  corrupt = true
  await assert.rejects(m.saveSafetyBackup(safety, store, first), /Verification/)
  corrupt = false
  assert.deepEqual(await m.localBackups(safety), beforeFailure)
  assert(!fs.readdirSync(safety.filesDir).some((name) => name.endsWith('.tmp')))
  assert.equal(await m.autoEnabled(), false)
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
  // 验证周、月各保留一份，7 个日备份不计入扩展配额。
  for (let i = 0; i < 15; i++) {
    const day = m.dayKey(new Date(2020, i, 1))
    fs.copyFileSync(current, tmp + '/monthly-' + day + '.pdca')
  }
  for (let i = 0; i < 6; i++) {
    const day = m.dayKey(new Date(2020, 0, 6 + i * 7))
    fs.copyFileSync(current, tmp + '/weekly-' + day + '.pdca')
  }
  fs.copyFileSync(current, tmp + '/weekly-2020-02-11.pdca')
  fs.copyFileSync(current, tmp + '/monthly-2021-03-02.pdca')
  await m.setExtendedRetention(true)
  assert.equal(await m.extendedRetention(), true)
  const latestBytes = fs.readFileSync(current)
  await denyPreview(() => m.runAutoBackup(ctx, store))
  assert.deepEqual(fs.readFileSync(current), latestBytes)
  assert.equal((await m.autoStatus()).pending, true)
  await m.runAutoBackup(ctx, store)
  const retained = await m.localBackups(ctx)
  assert.equal(retained.filter((n) => n.startsWith('auto-')).length, 7)
  const weeks = retained.filter((n) => n.startsWith('weekly-'))
  const months = retained.filter((n) => n.startsWith('monthly-'))
  assert.equal(weeks.length, 4)
  assert.equal(months.length, 12)
  assert(weeks.includes('weekly-2020-02-11.pdca'))
  assert(!weeks.includes('weekly-2020-02-10.pdca'))
  assert(months.includes('monthly-2021-03-02.pdca'))
  assert(!months.includes('monthly-2021-03-01.pdca'))
  for (const name of [weeks[0], months[0]]) {
    assert.deepEqual(fs.readFileSync(tmp + '/' + name), fs.readFileSync(current))
    assert.match(await m.restoreLocal(m.localSource(ctx, name), store, noop, false, check), /检查通过/)
  }
  await m.setExtendedRetention(false)
  assert.equal(await m.extendedRetention(), false)
  assert.deepEqual(await m.localBackups(ctx), retained)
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
