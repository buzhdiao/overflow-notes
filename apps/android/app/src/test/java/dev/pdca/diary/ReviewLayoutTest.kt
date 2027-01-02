package dev.pdca.diary

import org.junit.Assert.*
import org.junit.Test
import java.time.LocalDate

class ReviewLayoutTest {
    @Test fun quartersFollowCalendarAndCrossYearCorrectly() {
        val leap = LocalDate.of(2024, 2, 29)
        val first = LocalDate.of(2024, 1, 1)
        assertEquals(first, reviewStart("quarter", leap))
        for (month in 1..12) {
            val start = reviewStart("quarter", leap.withMonth(month))
            assertEquals(1, start.dayOfMonth)
            assertEquals(listOf(1, 4, 7, 10)[(month - 1) / 3], start.monthValue)
            val end = shiftReview("quarter", start, 1)
            assertEquals(start, reviewStart("quarter", end.minusDays(1)))
            assertEquals(end, reviewStart("quarter", end))
        }
        assertEquals(LocalDate.of(2023, 10, 1), shiftReview("quarter", first, -1))
        assertEquals(LocalDate.of(2025, 1, 1), shiftReview("quarter", first, 4))
        assertEquals(LocalDate.of(2024, 2, 26), reviewStart("week", leap))
        assertEquals(LocalDate.of(2024, 2, 1), reviewStart("month", leap))
        assertEquals(first, reviewStart("year", leap))
        assertEquals(LocalDate.of(2024, 12, 30), reviewStart("week", LocalDate.of(2025, 1, 1)))
    }

    @Test fun templateReordersWithoutReassigningFieldsOrOverwritingManualPlans() {
        val standard = ReviewLayout()
        val action = ReviewSlot(3, "下季度改进", "具体行动", true)
        val draft = standard.copy(slots = standard.slots.changed(3, action), chart = true, source = "c-mood").move(3, -3)
        assertEquals(listOf(3, 0, 1, 2), draft.slots.map { it.index })
        assertEquals(draft, ReviewLayout.parse(draft.encode()))
        assertEquals(standard, ReviewLayout.parse(""))
        val previous = json("fields" to listOf("去年计划", "执行", "检查", "上期 A"))
        val current = json("fields" to listOf("原计划", "进度", "结果", "下期计划"), "manual" to 0)
        val fields = reviewFields(current, previous)
        assertEquals("上期 A", fields[0])
        assertEquals("下期计划", fields[draft.slots.first().index])
        assertEquals("原计划", reviewFields(current, null)[0])
        assertEquals("原计划", reviewFields(current.put("manual", 1), previous)[0])
        assertEquals("", reviewFields(json("manual" to 1, "fields" to List(4) { "" }), previous)[0])
        assertEquals("上期 A", reviewFields(null, previous)[0])
        assertFalse(draft.encode().contains("下期计划"))
        assertTrue(runCatching { draft.copy(slots = draft.slots.changed(1, action)).encode() }.isFailure)
        assertTrue(runCatching { ReviewLayout.parse("""{"v":1,"slots":[]}""") }.isFailure)
    }

    @Test fun excerptsUseCardIdentitySkipDeletedDaysAndKeepAttachedPhotos() {
        val date = LocalDate.of(2025, 1, 2)
        val metric = CardSpec("c-distance", "里程", "number", unit = "km")
        val album = CardSpec("c-photo", "照片", "photo")
        val template = CardTemplate("health", "健康", 1, listOf(metric, album))
        val initial = Day(date, cards = CardSnapshot(template, mapOf(metric.id to "0"), mapOf(0 to album.id)).encode(),
            photos = listOf("4_custom", "5_good")).edit(5, "坚持运动")
        val later = initial.copy(date = date.plusDays(1), cards = CardSnapshot(
            template.copy(items = listOf(metric.copy(title = "步行距离"))), mapOf(metric.id to "1.5")).encode(),
            photos = emptyList())
        val removed = Day(date.minusDays(1), cards = CardSnapshot(
            template.copy(items = listOf(CardSpec("c-deleted", "不应出现")))).encode(), removed = true)
        val period = listOf(initial, later, removed)
        val sources = reviewSources(period)
        assertEquals("步行距离", sources[metric.id])
        assertFalse("c-deleted" in sources)
        assertTrue(listOf("5", "6", "7", album.id).all { it in sources })
        val records = reviewExcerpts(period, metric.id)
        assertEquals(listOf("1.5km", "0km"), records.map { it.text })
        assertEquals(listOf("步行距离", "里程"), records.map { it.title })
        assertEquals(listOf("4_custom"), reviewExcerpts(period, album.id).single().photos)
        assertEquals(listOf("5_good"), reviewExcerpts(period, "5").last().photos)
        assertEquals("坚持运动", reviewExcerpts(period, "5").first().text)
        assertTrue(reviewExcerpts(period, "7").isEmpty())
    }
}
