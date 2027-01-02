package dev.pdca.diary

import org.junit.Assert.*
import org.junit.Test
import java.io.*
import java.time.LocalDate
import java.util.zip.ZipFile

class PortableTest {
    private val media = object : Media {
        val parts = mutableMapOf<Pair<String, Int>, ByteArray>()
        override fun read(name: String, part: Int) = parts[name to part]
        override fun write(name: String, part: Int, data: ByteArray) { parts[name to part] = data }
    }
    private val first = LocalDate.parse("2025-01-01")
    private val second = first.plusDays(1)
    private val password = "secretpass"

    @Test fun inheritanceAndPostponement() {
        val task = Task.parse("- [ ] 读书")!!.line(">", second)
        val a = Day(first).edit(3, "明日计划").edit(0, task)
        val b = Day(second)
        val linked = resolveDays(listOf(a,b)).getValue(second)
        assertEquals("明日计划\n- [ ] 读书 〔延期1次〕", linked.fields[0])
        assertEquals(linked, Day.parse(linked.obj()))
        assertEquals("", resolveDays(listOf(a,b.edit(0,""))).getValue(second).fields[0])
        assertEquals("", resolveDays(listOf(a.copy(removed = true), b)).getValue(second).fields[0])
    }

    @Test fun encryptedRecordsAreBoundToTheirIdentity() {
        val key = Secrets.random()
        val sealed = Secrets.seal(key, PRIVATE, "隐私😀")
        assertEquals("隐私😀", Secrets.open(key, PRIVATE, sealed))
        assertThrows(Exception::class.java) { Secrets.open(key, "other", sealed) }
    }

    @Test fun backupRejectsDamageAndWrongPassword() {
        val out = ByteArrayOutputStream()
        val lib = Library(mutableListOf(Day(first, score = 0).edit(4, "私密随笔"), Day(second)))
        backup(lib, media, out, password)
        val bytes = out.toByteArray()
        assertFalse(bytes.decodeToString().contains("私密随笔"))
        assertEquals(lib.days, readBackup(bytes.inputStream(), media, password).days)
        assertThrows(Exception::class.java) { readBackup(bytes.inputStream(), media, "bad") }
        assertThrows(Exception::class.java) { readBackup(bytes.copyOf(bytes.size-1).inputStream(), media, password) }
        bytes[55] = (bytes[55].toInt() xor 1).toByte()
        assertThrows(Exception::class.java) { readBackup(bytes.inputStream(), media, password) }
    }

    @Test fun olderDaysKeepSectionIdentity() {
        val day = Day(first).edit(3, "明日计划").edit(4, "随笔")
        for (n in 4..5) {
            val old = day.obj().put("fields", org.json.JSONArray(day.fields.take(n)))
            val migrated = Day.parse(old)
            assertEquals(day.fields.take(n), migrated.fields.take(n))
            assertEquals(List(8-n) { "" }, migrated.fields.drop(n))
            assertTrue(migrated.edit(7, "经验").recorded())
        }
    }

    @Test fun malformedRecordsAreRejected() {
        for (bad in listOf(
            Day(first).obj().put("score", 4),
            Day(first).obj().put("score", 0.5),
            Day(first).obj().put("photos", "missing"),
            Day(first).obj().put("manualPlan", "false")
        )) assertThrows(IllegalArgumentException::class.java) { Day.parse(bad) }
        val lib = Library()
        val row = lib.record(Day(first))
        lib.add(row) { it }
        assertThrows(IllegalArgumentException::class.java) { lib.add(row) { it } }
    }

    @Test fun harmonyRoundTrip() {
        org.junit.Assume.assumeNotNull(System.getenv("PDCA_BRIDGE"))
        val folder = System.getenv("PDCA_BRIDGE")!!
        val old = ZipFile(File(folder, "legacy.zip")).use { readZip(it, media) }.days.single()
        assertEquals("次年计划", old.fields.first())
        assertEquals(8, old.fields.size)
        val image = old.photos.single()
        assertTrue(image.startsWith("1_"))
        assertArrayEquals(File(folder, "legacy.image").readBytes(), media.read(image, 0)!! + media.read(image, 1)!!)
        for (ext in listOf("zip","pdca")) {
            val input = File(folder, "harmony.$ext")
            val lib = if (ext == "zip") ZipFile(input).use { readZip(it, media) }
                else input.inputStream().use { readBackup(it, media, password) }
            assertEquals(3, lib.days.size)
            val layout = lib.days.first().layout
            assertEquals("daily", layout.id)
            assertEquals("c-note", layout.attachments[0])
            assertEquals("0", layout.custom.single { it.id == "c-energy" }.text)
            assertEquals("<script>随想 & 🌟</script>", layout.custom.single { it.id == "c-note" }.text)
            assertEquals(0, lib.days.first().score)
            assertNull(lib.days[1].score)
            assertEquals("A<&>😀", lib.days.first().fields[4])
            assertEquals(3, lib.days.first().photos.size)
            assertTrue(lib.days.first().photos.last().startsWith("7_"))
            assertEquals(listOf("及时沟通", "准备不足", "提前检查"), lib.days.first().fields.drop(5))
            lib.days[0] = lib.days.first().edit(7, "安卓经验")
            assertEquals("明天读书", resolveDays(lib.days)[second]!!.fields[0])
            if (ext == "pdca") {
                assertEquals(2, lib.notes.size)
                assertEquals(2, lib.privateRows.size)
                assertEquals(2, lib.reviews.size)
                val quarter = lib.reviews.single { it.getString("kind") == "quarter" }
                assertEquals("2025-04-01", quarter.getString("start"))
                assertEquals("季度改进", quarter.getJSONArray("fields").getString(3))
                val book = lib.books.single { it.getString("id") == "private" }
                val key = Secrets.derive("迁移密码😀1234", Secrets.decode(book.getString("salt")))
                assertEquals(proofFor("private"), Secrets.open(key, "private", book.getString("proof")))
                val note = lib.notes.single { it.getString("id") == "2" }
                assertEquals("""["标题","锁定笔记"]""", Secrets.open(key, "private/2", note.getString("content")))
                note.put("content", Secrets.seal(key, "private/2", """["标题","安卓笔记"]"""))
                assertEquals(proofFor(PRIVATE), Secrets.open(key, PRIVATE, lib.privateRows.first().getString("encrypted")))
                val row = lib.privateRows.last()
                val identity = "private-diary/2025-01-01"
                assertEquals("隐私日记", Secrets.open(key, identity, row.getString("encrypted")))
                row.put("encrypted", Secrets.seal(key, identity, "安卓隐私"))
                key.fill(0)
            }
            File(folder, "android.$ext").outputStream().use {
                if (ext == "zip") exportZip(lib, media, it) else backup(lib, media, it, password)
            }
        }
    }
}
