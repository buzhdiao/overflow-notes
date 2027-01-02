package dev.pdca.diary

import org.junit.Assert.*
import org.junit.Test
import java.io.File
import java.time.LocalDate
import java.util.zip.ZipFile

class ArchiveCardsTest {
    private val date = LocalDate.of(2026, 1, 1)
    private val raw = """{"v":1,"template":{"id":"t","version":1,"name":"日常","items":[{"id":"4","title":"随笔","kind":"text"},{"id":"c-1","kind":"number","title":"<分数>","stats":true}]},"values":[{"id":"c-1","text":"0"}]}"""
    private val media = object : Media {
        override fun read(name: String, part: Int): ByteArray? = error("排除的照片不应读取")
        override fun write(name: String, part: Int, data: ByteArray) = error("无需写入照片")
    }

    @Test fun zeroCustomValueCountsButEmptySnapshotDoesNot() {
        val day = Day(date, cards = raw)
        val blank = day.copy(date = date.plusDays(1), cards = raw.replace("\"0\"", "\"\""))
        assertTrue(day.recorded())
        assertFalse(blank.recorded())
        assertEquals(1, metricSeries(listOf(blank, day, day.copy(removed = true))).values.single().size)
        assertEquals(day, Day.parse(day.obj()))
        assertEquals(day, media.fillDay(day, blank, Day(date.minusDays(1)), MergeOptions(text = true)))
        assertEquals(day, media.fillDay(Day(date), day, Day(date.minusDays(1)), MergeOptions(text = true)))
        for (bad in listOf(raw.replace("number", "unknown"), raw.replace("\"0\"", "\"NaN\""),
            raw.replace("c-1", "4"), raw.replace("stats", "password"), raw.replace("\"v\":1","\"v\":2"))) {
            assertThrows(Exception::class.java) { Day.parse(day.copy(cards = bad).obj()) }
        }
    }

    @Test fun filteredZipNeverSerializesExcludedValuesOrInheritedPlan() {
        val day = Day(date, cards = raw, score = 23, tags = listOf("保密标签"), mood = "复杂",
            photos = listOf("4_raw"), weather = "旧地点", fields = Day(date).fields.changed(0,"昨日改进").changed(4,"随笔内容"))
        val lib = Library(mutableListOf(day))
        lib.weather[date.toString()] = observation(date,"秘密地点","晴",23.0,java.time.LocalTime.NOON)
        val options = ZipOptions(photos = false, location = false, tags = false, score = false, mood = false,
            cards = false, sections = List(8) { it != 3 && it != 4 })
        val path = File.createTempFile("filtered", ".zip")
        try {
            path.outputStream().use { exportZip(lib, media, it, options) }
            ZipFile(path).use { zip ->
                val content = zip.entries().asSequence().joinToString { zip.getInputStream(it).reader().readText() }
                for (secret in listOf("保密标签","秘密地点","旧地点","昨日改进","随笔内容","复杂","c-1","4_raw")) {
                    assertFalse(secret, secret in content)
                }
                val result = readZip(zip, media).days.single()
                assertNull(result.score)
                assertEquals("晴",result.weather)
                assertTrue(result.cards.isEmpty())
            }
            assertEquals(raw, lib.days.first().cards)
            path.outputStream().use { exportZip(lib, media, it, ZipOptions(photos = false)) }
            ZipFile(path).use { zip ->
                val html = zip.getInputStream(zip.getEntry("index.html")).reader().readText()
                assertTrue("&lt;分数&gt;" in html)
                assertFalse("<分数>" in html)
            }
        } finally { path.delete() }
    }

    @Test fun attachmentIndexesSurviveFilteringAndRejectBrokenReferences() {
        val day = Day(date, cards = raw, photos = listOf("4_plain","4_custom","0_plan")).withOwners(mapOf(1 to "c-1"))
        day.checkPhotos()
        val moved = day.keepPhotos(listOf("4_custom","0_plan"))
        assertEquals("c-1", moved.photoOwner("4_custom"))
        assertEquals(0, moved.layout.attachments.keys.single())
        assertTrue(day.keepPhotos(listOf("4_plain")).layout.attachments.isEmpty())
        assertThrows(Exception::class.java) { day.withOwners(mapOf(2 to "c-1")).checkPhotos() }
        val lib = Library(mutableListOf(day))
        val noCards = lib.forExport(ZipOptions(cards = false)).days.single()
        assertEquals(listOf("4_plain","0_plan"),noCards.photos)
        val noJournal = lib.forExport(ZipOptions(sections = List(8) { it != 4 })).days.single()
        assertEquals(moved.photos,noJournal.photos)
        assertEquals("c-1", noJournal.photoOwner("4_custom"))
    }

    @Test fun jpegSegmentsAcrossBlockBoundaries() {
        val tag = byteArrayOf(-1, 0xe1.toByte(), 0, 6, 69, 120, 105, 102)
        val sos = byteArrayOf(-1, 0xda.toByte(), 0, 8, 1, 1, 0, 0, 63, 0)
        val frame = byteArrayOf(-1, 0xc2.toByte(), 0, 11, 8, 0, 1, 0, 1, 1, 1, 17, 0)
        val tables = byteArrayOf(-1, 0xdb.toByte(), 0, 67) + ByteArray(65) +
            byteArrayOf(-1, 0xc4.toByte(), 0, 20) + ByteArray(18)
        val header = byteArrayOf(-1, 0xd8.toByte()) + tables + frame + sos
        val first = header + ByteArray(CHUNK - header.size - 2) { 7 }
        val last = sos + byteArrayOf(11, -1, 0, 45, -1, 0xd0.toByte(), 10, -1, 0xd9.toByte())
        fun clean(bytes: ByteArray): ByteArray {
            val output = java.io.ByteArrayOutputStream()
            val blocks = object : Media by media {
                override fun read(name: String, part: Int): ByteArray? {
                    if (part * CHUNK >= bytes.size) return null
                    return bytes.copyOfRange(part * CHUNK, minOf(bytes.size, (part + 1) * CHUNK))
                }
            }
            blocks.cleanJpeg("test", output::write)
            return output.toByteArray()
        }
        assertArrayEquals(first + last, clean(first + tag + last))
        assertThrows(Exception::class.java) { clean(first + tag) }
        assertThrows(Exception::class.java) { clean(first + last + tag) }
        assertThrows(Exception::class.java) { clean(byteArrayOf(1, 2, 3)) }
    }

    @Test fun retainedFilesFollowCalendarPeriods() {
        val dir = java.nio.file.Files.createTempDirectory("keep").toFile()
        try {
            val source = File(dir, "daily").apply { writeText("snapshot") }
            for (offset in 0L..48L) {
                val day = date.plusDays(offset)
                retainPeriod(source,day,"weekly",4)
                retainPeriod(source,day,"monthly",12)
            }
            assertEquals(4, dir.listFiles()!!.count { it.name.startsWith("weekly-") })
            assertEquals(2, dir.listFiles()!!.count { it.name.startsWith("monthly-") })
            assertEquals("snapshot", File(dir, "monthly-2026-01-31.pdca").readText())
        } finally { dir.deleteRecursively() }
        assertEquals(listOf(0L,0L,30000L,60000L,120000L,240000L,300000L), (1..7).map(::retryDelay))
    }
}
