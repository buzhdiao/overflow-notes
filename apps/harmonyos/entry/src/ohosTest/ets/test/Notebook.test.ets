import { abilityDelegatorRegistry } from '@kit.TestKit'
import { relationalStore } from '@kit.ArkData'
import { util } from '@kit.ArkTS'
import { describe, expect, it } from '@ohos/hypium'
import { openEncryptedStore } from '../../../main/ets/database/EncryptedStore'
import { NotebookStore, BookNote } from '../../../main/ets/database/NotebookStore'

export default function notebookTest() {
  describe('NotebookStore', () => {
    it('keepsOldNotesAndLocksPrivateTitlesAndText', 0, async () => {
      const context = abilityDelegatorRegistry.getAbilityDelegator().getAppContext()
      const name = 'test_' + util.generateRandomUUID() + '.db'
      const db = await openEncryptedStore(context, name)
      const store = new NotebookStore(db)
      try {
        await db.executeSql(`CREATE TABLE notes(title TEXT,content TEXT,pinned INTEGER DEFAULT 0,
          type TEXT DEFAULT 'note',updated_at INTEGER,created_at INTEGER)`)
        await db.executeSql("INSERT INTO notes(title,content,updated_at) VALUES ('旧标题','旧正文',1)")
        await store.initialize()
        await store.initialize()
        await store.unlock((await store.books())[0], '')
        expect((await store.notes())[0].title).assertEqual('旧标题')
        const password = util.generateRandomUUID()
        await store.create('私人', password)
        const book = (await store.books())[1]
        await store.unlock(book, password)
        const note = new BookNote()
        note.title = '私人标题'
        note.content = '正文'
        await store.save(note)
        store.lock()
        const rows = await db.querySql('SELECT title,content FROM notes WHERE book_id=?', [book.id])
        try {
          expect(rows.goToFirstRow()).assertTrue()
          expect(rows.getString(0)).assertEqual('')
          expect(rows.getString(1).includes(note.content)).assertFalse()
        } finally {
          rows.close()
        }
        let denied = false
        try {
          await store.unlock(book, password + 'x')
        } catch (_) {
          denied = true
        }
        expect(denied).assertTrue()
        await store.unlock(book, password)
        const opened = await store.notes()
        expect(opened.length).assertEqual(1)
        expect(opened[0].title).assertEqual(note.title)
        expect(opened[0].content).assertEqual(note.content)
        note.content = '修改后的正文'
        await store.save(note)
        expect((await store.notes(false, note.id))[0].content).assertEqual('正文')
        await store.remove(note.id)
        expect((await store.notes()).length).assertEqual(0)
        expect((await store.notes(true))[0].content).assertEqual(note.content)
        const fresh = util.generateRandomUUID()
        denied = false
        try {
          await store.changePassword(book, password + 'x', fresh)
        } catch (_) {
          denied = true
        }
        expect(denied).assertTrue()
        await store.changePassword(book, password, fresh)
        const updated = (await store.books())[1]
        await store.unlock(updated, fresh)
        await store.restore(note.id)
        expect((await store.notes())[0].content).assertEqual(note.content)
        expect((await store.notes(false, note.id))[0].content).assertEqual('正文')
        await store.remove(note.id)
        await db.executeSql('UPDATE notes SET deleted_at=1 WHERE note_uuid=?', [note.id])
        expect((await store.notes(true)).length).assertEqual(0)
        expect((await store.notes(false, note.id)).length).assertEqual(0)
        for (let attempt = 0; attempt < 3; attempt++) {
          try { await store.unlock(updated, password) } catch (_) {}
        }
        expect(await store.retry(updated) > 0).assertTrue()
        denied = false
        try {
          await store.unlock(updated, fresh)
        } catch (_) {
          denied = true
        }
        expect(denied).assertTrue()
      } finally {
        store.lock()
        await db.close()
        await relationalStore.deleteRdbStore(context, name)
      }
    })
  })
}
