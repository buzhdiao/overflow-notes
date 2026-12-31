import { relationalStore } from '@kit.ArkData'
import { cryptoFramework } from '@kit.CryptoArchitectureKit'
import { util } from '@kit.ArkTS'
import { atomic, LockedDrafts, retrySeconds, rotateRecords, secureTables, verifyPassword } from './SecureRecords'
import { enableFingerprint, fingerprintKey, forgetFingerprint, hasFingerprint } from '../common/NotebookFingerprint'
import { DatabaseHelper } from './DatabaseHelper'
import { seal, unseal, deriveKey } from '../common/PasswordCrypto'

export class Notebook {
  id: string = 'default'
  name: string = '默认笔记本'
  salt: string = ''
  proof: string = ''
}

export class BookNote {
  id: string = ''
  title: string = ''
  content: string = ''
  pinned: number = 0
  updated: number = 0
}

const RETENTION = 30 * 86400000
const base64 = new util.Base64Helper()

export class NotebookStore {
  private db: relationalStore.RdbStore
  private key?: cryptoFramework.SymKey
  private active: string = ''
  private generation: number = 0

  constructor(db: relationalStore.RdbStore = DatabaseHelper.getInstance().getStore()) {
    this.db = db
  }

  async initialize(): Promise<void> {
    await this.db.executeSql(`CREATE TABLE IF NOT EXISTS notebooks (
      id TEXT PRIMARY KEY, name TEXT NOT NULL, salt TEXT NOT NULL, proof TEXT NOT NULL)`)
    await this.db.executeSql("INSERT OR IGNORE INTO notebooks VALUES ('default', '默认笔记本', '', '')")
    const columns = await this.db.querySql('PRAGMA table_info(notes)')
    const names: string[] = []
    try {
      while (columns.goToNextRow()) names.push(columns.getString(1))
    } finally {
      columns.close()
    }
    if (!names.includes('book_id')) {
      await this.db.executeSql("ALTER TABLE notes ADD COLUMN book_id TEXT NOT NULL DEFAULT 'default'")
    }
    if (!names.includes('note_uuid')) await this.db.executeSql('ALTER TABLE notes ADD COLUMN note_uuid TEXT')
    if (!names.includes('deleted_at')) {
      await this.db.executeSql('ALTER TABLE notes ADD COLUMN deleted_at INTEGER NOT NULL DEFAULT 0')
    }
    await secureTables(this.db)
    await this.db.executeSql(`CREATE TABLE IF NOT EXISTS note_history (
      version INTEGER PRIMARY KEY AUTOINCREMENT, book_id TEXT NOT NULL, note_uuid TEXT NOT NULL,
      title TEXT NOT NULL, content TEXT NOT NULL, updated_at INTEGER NOT NULL)`)
    await this.db.executeSql('CREATE INDEX IF NOT EXISTS note_versions ON note_history(note_uuid,version)')
    await this.purge()
    await this.db.executeSql("UPDATE notes SET note_uuid = lower(hex(randomblob(16))) WHERE note_uuid IS NULL")
    await this.db.executeSql('CREATE UNIQUE INDEX IF NOT EXISTS notes_uuid ON notes(note_uuid)')
  }

  async books(): Promise<Notebook[]> {
    const rows = await this.db.querySql("SELECT id, name, salt, proof FROM notebooks ORDER BY id = 'default' DESC, name")
    const books: Notebook[] = []
    try {
      while (rows.goToNextRow()) {
        const book = new Notebook()
        book.id = rows.getString(0)
        book.name = rows.getString(1)
        book.salt = rows.getString(2)
        book.proof = rows.getString(3)
        books.push(book)
      }
    } finally {
      rows.close()
    }
    return books
  }

  async create(name: string, password: string): Promise<void> {
    if (!name.trim() || (password && password.length < 8)) throw new Error('Invalid notebook')
    const book = new Notebook()
    book.id = util.generateRandomUUID()
    book.name = name.trim()
    if (password) {
      const salt = (await cryptoFramework.createRandom().generateRandom(32)).data
      book.salt = base64.encodeToStringSync(salt)
      const key = await deriveKey(password, salt)
      try {
        book.proof = await seal(key, book.id, 'notebook')
      } finally {
        key.clearMem()
      }
    }
    await this.db.executeSql('INSERT INTO notebooks VALUES (?, ?, ?, ?)', [book.id, book.name, book.salt, book.proof])
  }

  lock(): void {
    this.generation++
    this.active = ''
    this.key?.clearMem()
    this.key = undefined
  }

  private async purge(): Promise<void> {
    const cutoff = Date.now() - RETENTION
    await atomic(this.db, async (tx: relationalStore.Transaction) => {
      await tx.execute(`DELETE FROM note_history WHERE note_uuid IN
        (SELECT note_uuid FROM notes WHERE type='note' AND deleted_at>0 AND deleted_at<=?)`, [cutoff])
      await tx.execute("DELETE FROM notes WHERE type='note' AND deleted_at>0 AND deleted_at<=?", [cutoff])
    })
  }

  retry(book: Notebook): Promise<number> {
    return retrySeconds(this.db, book.id)
  }

  async configureFingerprint(enabled: boolean): Promise<void> {
    if (!this.key) throw new Error('Locked')
    if (enabled) await enableFingerprint(this.active, this.key)
    else await forgetFingerprint(this.active)
  }

  async unlock(book: Notebook, password: string, fingerprint: boolean = false): Promise<void> {
    this.lock()
    const token = this.generation
    const current = (await this.books()).find((item: Notebook) => item.id === book.id)
    if (!current || current.salt !== book.salt || current.proof !== book.proof || token !== this.generation) {
      throw new Error('Changed notebook')
    }
    if (book.salt || book.proof) {
      const key = fingerprint ? await fingerprintKey(book.id) :
        await verifyPassword(this.db, book.id, book.salt, book.proof, password, 'notebook')
      try {
        if (fingerprint && await unseal(key, book.id, book.proof) !== 'notebook') throw new Error('Locked')
        const drafts = await new LockedDrafts(this.db, book.id).all()
        for (const id of Array.from(drafts.keys())) {
          const cipher = drafts.get(id)!
          await unseal(key, book.id + '/' + id, cipher)
          if (token !== this.generation) throw new Error('Locked')
          await this.write(book.id, id, '', cipher, true)
        }
        if (token !== this.generation) throw new Error('Locked')
        this.key = key
      } catch (_) {
        key.clearMem()
        throw new Error('Unable to unlock')
      }
    }
    this.active = book.id
  }

  async notes(trash: boolean = false, historyId: string = ''): Promise<BookNote[]> {
    if (!this.active) throw new Error('Locked')
    const book = this.active
    const key = this.key
    const token = this.generation
    if (trash) await this.purge()
    const rows = historyId ? await this.db.querySql(`SELECT note_uuid,title,content,0 AS pinned,updated_at
      FROM note_history WHERE book_id=? AND note_uuid=? ORDER BY version DESC`, [book, historyId]) :
      await this.db.querySql(`SELECT note_uuid,title,content,pinned,updated_at FROM notes
        WHERE book_id=? AND type='note' AND deleted_at ${trash ? '>' : '='} 0
        ORDER BY pinned DESC, updated_at DESC`, [book])
    const items: BookNote[] = []
    try {
      while (rows.goToNextRow()) {
        const note = new BookNote()
        note.id = rows.getString(0)
        note.title = rows.getString(1)
        note.content = rows.getString(2)
        if (key) {
          const pair = JSON.parse(await unseal(key, book + '/' + note.id, note.content)) as string[]
          note.title = pair[0]
          note.content = pair[1]
        }
        note.pinned = rows.getLong(3)
        note.updated = rows.getLong(4)
        items.push(note)
      }
    } finally {
      rows.close()
    }
    if (token !== this.generation) throw new Error('Locked')
    return items
  }

  async save(note: BookNote): Promise<void> {
    if (!this.active) throw new Error('Locked')
    const book = this.active
    const key = this.key
    if (!note.id) note.id = util.generateRandomUUID()
    const id = note.id
    const title = key ? '' : note.title
    const content = key ? await seal(key, book + '/' + id,
      JSON.stringify([note.title, note.content])) : note.content
    if (key) await new LockedDrafts(this.db, book).put(id, content)
    await this.write(book, id, title, content, !!key)
    note.updated = Date.now()
  }

  private async write(book: string, id: string, title: string, content: string, encrypted: boolean): Promise<void> {
    const now = Date.now()
    await atomic(this.db, async (tx: relationalStore.Transaction) => {
      await tx.execute(`INSERT INTO note_history(book_id,note_uuid,title,content,updated_at)
        SELECT book_id,note_uuid,title,content,updated_at FROM notes
        WHERE book_id=? AND note_uuid=? AND type='note' AND deleted_at=0`, [book, id])
      await tx.execute(`DELETE FROM note_history WHERE note_uuid=? AND version NOT IN
        (SELECT version FROM note_history WHERE note_uuid=? ORDER BY version DESC LIMIT 20)`, [id, id])
      await tx.execute(`INSERT INTO notes (book_id,note_uuid,title,content,created_at,updated_at,type)
        VALUES (?,?,?,?,?,?,'note') ON CONFLICT(note_uuid) DO UPDATE SET
        title=excluded.title, content=excluded.content, updated_at=excluded.updated_at
        WHERE book_id=excluded.book_id AND type='note' AND deleted_at=0`, [book, id, title, content, now, now])
      if (encrypted) await new LockedDrafts(this.db, book).remove(tx, id)
    })
  }

  async remove(id: string): Promise<void> {
    if (!this.active) throw new Error('Locked')
    await this.db.executeSql("UPDATE notes SET deleted_at=? WHERE book_id=? AND note_uuid=? AND type='note' AND deleted_at=0",
      [Date.now(), this.active, id])
  }

  async restore(id: string): Promise<void> {
    if (!this.active) throw new Error('Locked')
    await this.db.executeSql("UPDATE notes SET deleted_at=0 WHERE book_id=? AND note_uuid=? AND type='note' AND deleted_at>?",
      [this.active, id, Date.now() - RETENTION])
  }

  async removeEmptyBook(): Promise<void> {
    const id = this.active
    if (!id || id === 'default') throw new Error('Protected notebook')
    await this.purge()
    const rows = await this.db.querySql('SELECT 1 FROM notes WHERE book_id=? LIMIT 1', [id])
    try {
      if (rows.goToFirstRow()) throw new Error('Not empty')
    } finally {
      rows.close()
    }
    if (this.key && await hasFingerprint(id)) await forgetFingerprint(id)
    if (this.active !== id) throw new Error('Locked')
    await this.db.executeSql('DELETE FROM notebooks WHERE id=? AND NOT EXISTS (SELECT 1 FROM notes WHERE book_id=?)',
      [id, id])
    this.lock()
  }

  async changePassword(book: Notebook, password: string, next: string): Promise<void> {
    if (this.active !== book.id || !this.key || next.length < 8) throw new Error('Locked')
    const token = this.generation
    if ((await new LockedDrafts(this.db, book.id).all()).size) throw new Error('Pending drafts')
    const old = await verifyPassword(this.db, book.id, book.salt, book.proof, password, 'notebook')
    try {
      const salt = (await cryptoFramework.createRandom().generateRandom(32)).data
      const fresh = await deriveKey(next, salt)
      try {
        const proof = await seal(fresh, book.id, 'notebook')
        const fingerprint = await hasFingerprint(book.id)
        await atomic(this.db, async (tx: relationalStore.Transaction) => {
          await rotateRecords(tx, "SELECT note_uuid AS identity,note_uuid,content FROM notes WHERE book_id=? AND type='note'",
            [book.id], 'UPDATE notes SET content=? WHERE note_uuid=?', book.id + '/', old, fresh)
          await rotateRecords(tx, 'SELECT CAST(version AS TEXT),note_uuid,content FROM note_history WHERE book_id=?',
            [book.id], 'UPDATE note_history SET content=? WHERE version=?', book.id + '/', old, fresh)
          if (token !== this.generation) throw new Error('Locked')
          await tx.execute('UPDATE notebooks SET salt=?,proof=? WHERE id=?',
            [base64.encodeToStringSync(salt), proof, book.id])
          if (fingerprint) await forgetFingerprint(book.id)
        })
        this.lock()
      } finally {
        fresh.clearMem()
      }
    } finally {
      old.clearMem()
    }
  }
}
