import { DiaryMerge } from './DiaryMerge'
import { DatabaseHelper } from '../database/DatabaseHelper'
import { BackupStream } from './BackupStream'

interface StoredBook {
  id: string
  name: string
  salt: string
  proof: string
}

interface StoredNote {
  id: string
  title: string
  content: string
  pinned: number
  tags: string
  created: number
  updated: number
}

// 直接备份密文，不解锁笔记本，也不把密码放入备份。
export async function writeNotebooks(stream: BackupStream): Promise<void> {
  // 笔记本密钥凭据和笔记密文取自同一查询快照，避免自动备份期间修改密码造成混用。
  const rows = await DatabaseHelper.getInstance().getStore().querySql(`
    SELECT b.id,b.name,b.salt,b.proof,COALESCE(n.note_uuid,''),n.title,n.content,n.pinned,n.tags,n.created_at,n.updated_at
    FROM notebooks b LEFT JOIN notes n ON n.book_id=b.id AND n.type='note' AND n.deleted_at=0
    ORDER BY b.id, n.note_uuid`)
  try {
    await stream.writeText('BOOKS1')
    let last = ''
    while (rows.goToNextRow()) {
      const id = rows.getString(0)
      if (id !== last) {
        if (last) await stream.writeText('NEXT')
        const book: StoredBook = {
          id: id, name: rows.getString(1), salt: rows.getString(2), proof: rows.getString(3)
        }
        await stream.writeText(JSON.stringify(book))
        last = id
      }
      if (!rows.getString(4)) continue
      const note: StoredNote = {
        id: rows.getString(4), title: rows.getString(5), content: rows.getString(6),
        pinned: rows.getLong(7), tags: rows.getString(8), created: rows.getLong(9), updated: rows.getLong(10)
      }
      await stream.writeText(JSON.stringify(note))
    }
    if (last) await stream.writeText('NEXT')
  } finally {
    rows.close()
  }
}

export async function restoreNotebooks(stream: BackupStream, merge: DiaryMerge): Promise<number> {
  const tx = merge.transaction()
  const existing = new Map<string, StoredBook>()
  const rows = await DatabaseHelper.getInstance().getStore().querySql('SELECT id,name,salt,proof FROM notebooks')
  try {
    while (rows.goToNextRow()) {
      const book: StoredBook = {
        id: rows.getString(0), name: rows.getString(1), salt: rows.getString(2), proof: rows.getString(3)
      }
      existing.set(book.id, book)
    }
  } finally {
    rows.close()
  }
  let count = 0
  let text = await stream.readText()
  while (text !== 'END') {
    const book = JSON.parse(text) as StoredBook
    const local = existing.get(book.id)
    if (typeof book.name !== 'string' || !book.name || typeof book.id !== 'string' || !book.id ||
      typeof book.salt !== 'string' || typeof book.proof !== 'string' ||
      (!!book.salt !== !!book.proof)) throw new Error('Invalid notebook')
    const conflict = !!local && (local.salt !== book.salt || local.proof !== book.proof)
    if (conflict) {
      if (!merge.skipConflicts) throw new Error('Protected conflict')
      merge.conflicts++
    }
    if (!local) {
      await tx.execute('INSERT INTO notebooks VALUES (?, ?, ?, ?)', [book.id, book.name, book.salt, book.proof])
      existing.set(book.id, book)
    }
    text = await stream.readText()
    while (text !== 'NEXT') {
      const note = JSON.parse(text) as StoredNote
      if (typeof note.id !== 'string' || !note.id || typeof note.title !== 'string' || typeof note.content !== 'string' ||
        typeof note.tags !== 'string' || !Number.isSafeInteger(note.pinned) || !Number.isSafeInteger(note.created) ||
        !Number.isSafeInteger(note.updated)) {
        throw new Error('Invalid note')
      }
      if (!conflict) {
        await tx.execute(`INSERT OR IGNORE INTO notes
          (book_id,note_uuid,title,content,pinned,tags,created_at,updated_at,type) VALUES (?,?,?,?,?,?,?,?,'note')`,
          [book.id, note.id, note.title, note.content, note.pinned, note.tags, note.created, note.updated])
        count++
      }
      text = await stream.readText()
    }
    text = await stream.readText()
  }
  return count
}
