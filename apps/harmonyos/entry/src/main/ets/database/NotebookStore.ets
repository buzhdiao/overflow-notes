import { relationalStore } from '@kit.ArkData'
import { cryptoFramework } from '@kit.CryptoArchitectureKit'
import { util } from '@kit.ArkTS'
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

  async unlock(book: Notebook, password: string): Promise<void> {
    this.lock()
    const token = this.generation
    if (book.salt || book.proof) {
      const key = await deriveKey(password, base64.decodeSync(book.salt))
      try {
        if (await unseal(key, book.id, book.proof) !== 'notebook' || token !== this.generation) {
          throw new Error('Locked')
        }
        this.key = key
      } catch (_) {
        key.clearMem()
        throw new Error('Unable to unlock')
      }
    }
    this.active = book.id
  }

  async notes(): Promise<BookNote[]> {
    if (!this.active) throw new Error('Locked')
    const book = this.active
    const key = this.key
    const token = this.generation
    const rows = await this.db.querySql(`SELECT note_uuid, title, content, pinned, updated_at FROM notes
      WHERE book_id = ? AND type = 'note' ORDER BY pinned DESC, updated_at DESC`, [book])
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
    const id = note.id || util.generateRandomUUID()
    const title = this.key ? '' : note.title
    const content = this.key ? await seal(this.key, book + '/' + id,
      JSON.stringify([note.title, note.content])) : note.content
    const now = Date.now()
    if (note.id) {
      await this.db.executeSql("UPDATE notes SET title=?, content=?, updated_at=? WHERE book_id=? AND note_uuid=? AND type='note'",
        [title, content, now, book, id])
    } else {
      await this.db.executeSql(`INSERT INTO notes (book_id,note_uuid,title,content,created_at,updated_at,type)
        VALUES (?,?,?,?,?,?,'note')`, [book, id, title, content, now, now])
    }
    note.id = id
    note.updated = now
  }

  async remove(id: string): Promise<void> {
    if (!this.active) throw new Error('Locked')
    await this.db.executeSql("DELETE FROM notes WHERE book_id=? AND note_uuid=? AND type='note'", [this.active, id])
  }

  async removeEmptyBook(): Promise<void> {
    if (!this.active || this.active === 'default') throw new Error('Protected notebook')
    await this.db.executeSql('DELETE FROM notebooks WHERE id=? AND NOT EXISTS (SELECT 1 FROM notes WHERE book_id=?)',
      [this.active, this.active])
  }
}
