package dev.pdca.diary

import org.junit.Assert.*
import org.junit.Test
import java.time.LocalDate

private class MemoryStorage : DiaryStorage, DiaryDao {
    private var records = mutableMapOf<Pair<String, String>, Record>()
    private var pictures = mutableMapOf<Pair<String, Int>, ByteArray>()
    var fail = ""
    override fun dao() = this
    override fun checkIntegrity() = true
    override fun <T> atomic(action: () -> T): T {
        val before = records.toMutableMap()
        val images = pictures.toMutableMap()
        try { return action() } catch (e: Exception) { records = before; pictures = images; throw e }
    }
    override fun all(kind: String) = records.values.filter { it.kind == kind }.sortedBy { it.uid }
    override fun get(kind: String, uid: String) = records[kind to uid]
    override fun put(row: Record) {
        check(row.kind != fail)
        records[row.kind to row.uid] = row
    }
    override fun remove(kind: String, uid: String) { records.remove(kind to uid) }
    override fun add(pic: Picture) { pictures[pic.name to pic.part] = pic.bytes }
    override fun block(name: String, part: Int) = pictures[name to part]
    override fun parts(name: String) = pictures.keys.count { it.first == name }
    override fun names() = pictures.keys.map { it.first }.distinct()
    override fun discard(name: String) { pictures.keys.removeAll { it.first == name } }
}

class StorageTest {
    private val db = MemoryStorage()
    private val store = Store(db)
    private val stamp = "2026-12-30"
    private val date = LocalDate.parse(stamp)

    @Test fun restoreSelectionDoesNotWriteUnselectedPicturesOrCredentials() {
        val older = date.minusDays(1)
        store.write("4_skip", 0, byteArrayOf(9))
        store.put("private", "key", json("salt" to "existing","encrypted" to "key"))
        val lib = Library(mutableListOf(Day(older, photos = listOf("4_skip")), Day(date).edit(4,"目标日期")))
        lib.privateRows.add(json("stamp" to "key","salt" to "incoming","encrypted" to "other"))
        lib.privateRows.add(json("stamp" to older.toString(),"encrypted" to "skip"))
        lib.reviews.add(json("kind" to "year","start" to "2026-01-01"))
        for (name in listOf("工作","生活")) {
            lib.books.add(json("id" to name,"name" to name,"salt" to "","proof" to ""))
            lib.notes.add(json("id" to name,"book" to name))
        }
        store.merge(lib, false, MergeOptions(startDay = date, bookName = "生活", reviews = false))
        assertTrue(db.names().isEmpty())
        assertNull(store.get("day", older.toString()))
        assertEquals("目标日期", store.raw(date).fields[4])
        assertEquals("existing",store.get("private","key")!!.getString("salt"))
        assertNull(store.get("private",older.toString()))
        assertTrue(store.rows("review").isEmpty())
        assertEquals("生活", store.rows("note").single().getString("book"))
        assertEquals("生活", store.rows("book").single().getString("name"))
        assertThrows(Exception::class.java) { store.merge(lib, true, MergeOptions(startDay = date, endDay = older)) }
    }

    @Test fun previewAndPhotoMovesPreserveVersions() {
        store.write("7_original", 0, byteArrayOf(1))
        store.save(Day(date, score = 0, photos = listOf("7_original")).edit(5,"本地"))
        val incoming = Day(date, score = 90, photos = listOf("7_dup","6_same","7_new"))
            .edit(5, "冲突").edit(6, "补齐").edit(7, "复查")
        fun run(preview: Boolean) = store.transaction {
            store.write("7_dup", 0, byteArrayOf(1))
            store.write("6_same", 0, byteArrayOf(1))
            store.write("7_new", 0, byteArrayOf(2))
            val report = store.merge(Library(mutableListOf(incoming)), false,
                MergeOptions(text = true, score = true, photos = true))
            if (preview) throw ImportPreview(report) {}
            report
        }
        val preview = assertThrows(ImportPreview::class.java) { run(true) }
        assertEquals(listOf("7_original"), db.names())
        assertEquals("", store.raw(date).fields[6])
        assertEquals(preview.summary, run(false))
        val result = store.raw(date)
        assertEquals(0, result.score)
        assertEquals(listOf("本地", "补齐", "复查"), result.fields.drop(5))
        assertEquals(listOf("7_original","6_same","7_new"), result.photos)
        store.movePicture(date, "7_new", 5)
        store.cleanMedia()
        assertArrayEquals(byteArrayOf(2), store.read("7_new", 0))
        assertTrue(store.raw(date).photos.last().startsWith("5_"))
        assertTrue(store.checkStorage().contains("0 张缺失"))
    }

    @Test fun privateDraftSurvivesInterruptedWriteAndKeyChange() {
        val (proof, key) = credentials(PRIVATE, "original")
        val identity = "private-diary/" + stamp
        store.put("private", "key", proof.put("stamp","key"))
        fun save(body: String) = store.drafts.save("private", stamp,
            json("stamp" to stamp, "salt" to "", "encrypted" to Secrets.seal(key, identity, body)), true, false)
        save("第一版")
        db.fail = "private"
        assertThrows(Exception::class.java) { save("第二版") }
        assertFalse(store.rows("draft").single().toString().contains("第二版"))
        db.fail = ""
        val restarted = Store(db)
        restarted.drafts.retry()
        assertTrue(restarted.rows("draft").isEmpty())
        db.fail = "privateHistory"
        assertThrows(Exception::class.java) { restarted.rotate(PRIVATE, "original", "updated1") }
        assertEquals("第二版", Secrets.open(key, identity, restarted.get("private",stamp)!!.getString("encrypted")))
        db.fail = ""
        restarted.rotate(PRIVATE, "original", "updated1")
        assertThrows(Exception::class.java) { restarted.checkActiveKey(PRIVATE, key) }
        val fresh = unlock(restarted, PRIVATE, restarted.get("private","key")!!, "updated1")
        val history = restarted.rows("privateHistory").single().getJSONObject("value")
        assertEquals("第一版", Secrets.open(fresh, identity, history.getString("encrypted")))
        val sealed = restarted.get("private", stamp)!!.getString("encrypted")
        assertEquals("第二版", Secrets.open(fresh, identity, sealed))
        assertThrows(Exception::class.java) { Secrets.open(key, identity, sealed) }
    }

    @Test fun encryptedNotebookIncludesTrashAndHistory() {
        val (proof,key) = credentials("book1", "password1")
        store.put("book","book1",proof.put("name","测试").put("id","book1"))
        val row = json("id" to "a", "book" to "book1", "content" to Secrets.seal(key, "book1/a", "之前"))
        store.drafts.save("note", "a", row, false, false)
        store.drafts.save("note", "a", row.put("deleted", 1), true, true)
        store.rotate("book1", "password1", "password2")
        val fresh = unlock(store,"book1",store.get("book","book1")!!,"password2")
        assertTrue(store.get("note","a")!!.has("deleted"))
        for (item in listOf(store.get("note","a")!!, store.rows("noteHistory").single().getJSONObject("value"))) {
            assertEquals("之前", Secrets.open(fresh, "book1/a", item.getString("content")))
        }
    }

    @Test fun previewUsesPhotoContentsAndSectionRatherThanGeneratedIds() {
        store.write("7_a", 0, byteArrayOf(1))
        store.write("7_b", 0, byteArrayOf(1))
        store.write("7_c", 0, byteArrayOf(2))
        store.write("5_b", 0, byteArrayOf(1))
        fun preview(name: String) = Library(mutableListOf(Day(date, photos = listOf(name)))).previewId(store)
        assertEquals(preview("7_a"), preview("7_b"))
        assertNotEquals(preview("7_a"), preview("7_c"))
        assertNotEquals(preview("7_a"), preview("5_b"))
    }

    @Test fun goalSelectionAndStreak() {
        assertEquals("- [x] 阅读", appendGoals("- [x] 阅读", "- [ ] 阅读"))
        val item = Task.parse("- [-] 阅读 〔延期2次〕 〔放弃：时间冲突〕")!!
        assertEquals("时间冲突", item.reason)
        assertEquals("- [ ] 阅读 〔延期2次〕", item.line(" "))
        assertEquals(2, streak(setOf(date, date.minusDays(1), date.minusDays(3)), date))
    }
}
