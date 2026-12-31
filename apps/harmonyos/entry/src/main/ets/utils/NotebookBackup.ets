import { relationalStore } from '@kit.ArkData'
import { DatabaseHelper } from '../database/DatabaseHelper'
import { NotebookStore, Notebook } from '../database/NotebookStore'
import { BackupStream } from './BackupStream'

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
  const books = await new NotebookStore().books()
  await stream.writeText('BOOKS1')
  for (const book of books) {
    await stream.writeText(JSON.stringify(book))
    const rows = await DatabaseHelper.getInstance().getStore().querySql(
      "SELECT note_uuid,title,content,pinned,tags,created_at,updated_at FROM notes WHERE book_id=? AND type='note'",
      [book.id])
    try {
      while (rows.goToNextRow()) {
        const note: StoredNote = {
          id: rows.getString(0), title: rows.getString(1), content: rows.getString(2),
          pinned: rows.getLong(3), tags: rows.getString(4), created: rows.getLong(5), updated: rows.getLong(6)
        }
        await stream.writeText(JSON.stringify(note))
      }
    } finally {
      rows.close()
    }
    await stream.writeText('NEXT')
  }
}

export async function restoreNotebooks(stream: BackupStream, tx: relationalStore.Transaction): Promise<number> {
  const existing = await new NotebookStore().books()
  let count = 0
  let text = await stream.readText()
  while (text !== 'END') {
    const book = JSON.parse(text) as Notebook
    const local = existing.find((item: Notebook) => item.id === book.id)
    if (!book.name || !book.id || (!!book.salt !== !!book.proof) ||
      (local && (local.salt !== book.salt || local.proof !== book.proof))) throw new Error('Book conflict')
    if (!local) {
      await tx.execute('INSERT INTO notebooks VALUES (?, ?, ?, ?)', [book.id, book.name, book.salt, book.proof])
      existing.push(book)
    }
    text = await stream.readText()
    while (text !== 'NEXT') {
      const note = JSON.parse(text) as StoredNote
      if (!note.id || typeof note.title !== 'string' || typeof note.content !== 'string') {
        throw new Error('Invalid note')
      }
      await tx.execute(`INSERT OR IGNORE INTO notes
        (book_id,note_uuid,title,content,pinned,tags,created_at,updated_at,type) VALUES (?,?,?,?,?,?,?,?,'note')`,
        [book.id, note.id, note.title, note.content, note.pinned, note.tags, note.created, note.updated])
      count++
      text = await stream.readText()
    }
    text = await stream.readText()
  }
  return count
}
