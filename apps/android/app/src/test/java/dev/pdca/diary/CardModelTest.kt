package dev.pdca.diary

import org.junit.Assert.*
import org.junit.Test
import java.time.LocalDate

class CardModelTest {
    private val date = LocalDate.of(2027, 1, 31)
    private val empty = Day(date)
    private val simple = cardPresets.single { it.id == "simple" }
    private val work = cardPresets.single { it.id == "work" }

    @Test fun dateRulesAndOldDays() {
        val base = CardLibrary(defaultId = "life", weekday = "growth", weekend = "night",
            monthEnd = "work", dates = mapOf(date to "simple"))
        val rules = CardLibrary.parse(base.encode())
        assertEquals(base, rules)
        assertEquals("simple", rules.select(date).id)
        assertEquals("work", rules.copy(dates = emptyMap()).select(date).id)
        assertEquals("night", rules.select(date.minusDays(1)).id)
        assertEquals("growth", rules.select(date.minusDays(2)).id)
        assertEquals("life", rules.copy(weekday = "").select(date.minusDays(2)).id)
        assertEquals("daily", CardLibrary().select(date).id)
        val old = empty.edit(4, "之前的随笔")
        assertEquals("", bindCards(old, old.edit(5, "补写"), base.encode(), null).cards)
        val bound = bindCards(empty, old, base.encode(), null)
        assertEquals("simple", bound.layout.id)
        assertEquals(bound.cards, bindCards(bound, bound.copy(score = 0), "", null).cards)
    }

    @Test fun appliesWithoutLosingHiddenTextImagesOrNumericZero() {
        val original = empty.edit(0, "不变").copy(photos = listOf("7_uuid")).applyCards(work, null)
        val first = CardSnapshot.parse(original.cards).edit(original, "c-progress", "0")
        val second = first.applyCards(simple, null)
        val contents = CardSnapshot.parse(second.cards)
        assertEquals("0", contents.values["c-progress"])
        assertTrue(contents.template.items.filter { it.id != "4" }.all { it.hidden })
        assertTrue(contents.template.items.any { it.id == "7" })
        assertEquals("不变", second.fields[0])
        assertEquals(first.photos, second.photos)
        val restored = second.applyCards(work, null)
        assertTrue(restored.layout.custom.any { it.id == "c-progress" && it.text == "0" && it.stats && !it.hidden })
        assertEquals(restored, Day.parse(restored.obj()))
    }

    @Test fun copyUnfinishedAndReferenceRespectExistingEdits() {
        val layout = CardTemplate("carry", "结转", 1, listOf(
            CardSpec("c-list", "计划", "check", carry = "unfinished"),
            CardSpec("c-value", "记录", seed = "初始", carry = "copy"),
            CardSpec("c-view", "回顾", carry = "reference"),
            builtInCard(4).copy(seed = "新建随笔")
        ))
        val prior = Day(date.minusDays(1), cards = CardSnapshot(layout, mapOf(
            "c-list" to "- [ ] 留下\n- [x] 完成\n- [-] 放弃", "c-value" to "昨日", "c-view" to "参考"
        )).encode())
        val first = bindCards(empty, empty.edit(4, "手写"), CardLibrary(listOf(layout), layout.id).encode(), prior)
        val snapshot = CardSnapshot.parse(first.cards)
        assertEquals("手写", first.fields[4])
        assertEquals("- [ ] 留下", snapshot.values["c-list"])
        assertEquals("昨日", snapshot.values["c-value"])
        assertNull(snapshot.values["c-view"])
        assertEquals("参考", yesterdayText(layout.items[2], prior))
        val cleared = snapshot.edit(first, "c-value", "")
        assertEquals("", CardSnapshot.parse(cleared.applyCards(layout, prior).cards).values["c-value"])
        val recorded = appendCardVoice(first, "c-list", "语音")
        assertEquals("- [ ] 留下\n- [ ] 语音", CardSnapshot.parse(recorded.cards).values["c-list"])
        assertEquals("初始", CardSnapshot.parse(empty.applyCards(layout, prior.copy(removed = true)).cards).values["c-value"])
    }

    @Test fun libraryEditsDoNotMutateSnapshotsAndExchangeHasNoValues() {
        val original = CardLibrary().save(work)
        val custom = original.templates.single()
        assertNotEquals(work.id, custom.id)
        val day = empty.applyCards(custom, null)
        val edited = original.save(custom.copy(name = "改名"))
        assertEquals(2, edited.templates.single().version)
        assertEquals(custom, CardSnapshot.parse(day.cards).template)
        assertEquals(custom, CardTemplate.importDefinition(custom.obj().toString()))
        assertTrue(runCatching { CardTemplate.importDefinition(day.cards) }.isFailure)
        assertTrue(runCatching { CardTemplate.importDefinition(custom.obj().put("values", "正文").toString()) }.isFailure)
        assertTrue(runCatching { CardSnapshot.parse(day.cards).edit(day, "c-progress", "101") }.isFailure)
        val group = custom.items.filter { it.group == "工作" }
        val combined = simple.addGroup(group).move(1, -1, true)
        assertEquals(group, combined.items.take(group.size))
        assertEquals(simple.items.single().id, combined.items.last().id)
    }

    @Test fun quickJournalAndGroupNavigation() {
        val blank = empty.applyCards(work, null)
        val journal = blank.revealField(4, "10:15  意外的收获")
        assertTrue(journal.layout.items.any { it.id == "4" && !it.hidden })
        assertEquals("10:15  意外的收获", journal.fields[4])
        val hidden = journal.applyCards(work, null)
        assertTrue(hidden.layout.items.any { it.id == "4" && it.hidden })
        assertTrue(hidden.revealField(4, "继续").layout.items.any { it.id == "4" && !it.hidden })
        val list = List(4) { CardSpec("c-$it", "卡片$it", group = if (it < 2) "A" else "B") }
        val moved = work.copy(items = list).move(0, 1, true)
        assertEquals(listOf("B","B","A","A"), moved.items.map { it.group })
        assertEquals(list, moved.move(2, -1, true).items)
    }

    @Test fun photoOwnersSurviveEditsLayoutSwitchAndDeletionBeforeTheImage() {
        val journal = builtInCard(4)
        val album = CardSpec("c-gallery", "相片", kind = "photo")
        val notes = CardSpec("c-trip", "出行")
        val layout = CardTemplate("travel", "旅行", 1, listOf(journal, album, notes))
        val attached = empty.applyCards(layout, null).copy(photos = listOf("1_old","4_free","4_photo","4_text"))
            .reassignCardPhoto("4_photo", album.id).reassignCardPhoto("4_text", notes.id)
        assertEquals(listOf("4_free"), attached.photosFor(journal))
        assertEquals(listOf("4_photo"), attached.photosFor(album))
        assertEquals(listOf("4_text"), attached.photosFor(notes))
        val edited = CardSnapshot.parse(attached.cards).edit(attached, notes.id, "旅行日记")
        val hidden = edited.applyCards(simple, null)
        assertEquals(attached.layout.attachments, hidden.layout.attachments)
        val restored = Day.parse(hidden.obj()).applyCards(layout, null)
        assertEquals(listOf("4_photo"), restored.photosFor(album))
        val next = restored.keepPhotos(restored.photos.drop(1))
        assertEquals(mapOf(1 to album.id, 2 to notes.id), next.layout.attachments)
        val removed = next.keepPhotos(next.photos - "4_photo")
        assertEquals(mapOf(1 to notes.id), removed.layout.attachments)
        val returned = removed.reassignCardPhoto("4_text", null)
        assertEquals(listOf("4_free","4_text"), returned.photosFor(journal))
        assertTrue(returned.layout.attachments.isEmpty())
        assertTrue(runCatching { attached.reassignCardPhoto("1_old", album.id) }.isFailure)
    }

    @Test fun typingUndoRedoPreservesOtherEditsAndAutomaticPlan() {
        val inherited = empty.copy(fields = empty.fields.changed(0, "昨日 A")).applyCards(work, null)
        assertFalse(inherited.revealField(0).manual)
        val initial = inherited.edit(0, "写")
        val result = initial.edit(0, "写完")
        val history = CardEdits().recorded("0", inherited, initial, 100).recorded("0", initial, result, 120)
        val changed = result.copy(score = 42, photos = listOf("4_picture"))
        val (back, redo) = history.step(changed, false)
        assertFalse(back.manual)
        assertEquals("昨日 A", back.fields[0])
        assertEquals(42, back.score)
        assertEquals(changed.photos, back.photos)
        assertEquals(changed, redo.step(back, true).first)
        val checklist = appendCardVoice(back, "c-check", "阅读")
        val next = redo.recorded("c-check", back, checklist, 500)
        assertTrue(next.future.isEmpty())
        val (undone, nextRedo) = next.step(checklist, false)
        assertEquals("", undone.layout.custom.first { it.id == "c-check" }.text)
        assertEquals(checklist, nextRedo.step(undone, true).first)
        assertTrue(runCatching { history.step(changed.edit(0, "外部更新"), false) }.isFailure)
    }

    @Test fun weekdayVisibilityOnlyAffectsInitialAutomaticSelection() {
        val weekly = CardSpec("c-week", "工作", seed = "提示", days = "135")
        val template = CardTemplate("weekly", "周期", 2, listOf(
            weekly, builtInCard(4).copy(days = "67"), builtInCard(0), builtInCard(7).copy(hidden = true)))
        val library = CardLibrary(listOf(template), defaultId = template.id)
        val raw = library.encode()
        assertEquals(library, CardLibrary.parse(raw))
        assertEquals(template, CardTemplate.importDefinition(template.obj().toString()))
        val sunday = bindCards(empty, empty.copy(score = 0), raw, null)
        val hidden = CardSnapshot.parse(sunday.cards)
        assertTrue(hidden.template.items.first().hidden)
        assertEquals("135", hidden.template.items.first().days)
        assertNull(hidden.values[weekly.id])
        assertFalse(hidden.template.items[1].hidden)
        assertFalse(hidden.template.items[2].hidden)
        assertTrue(hidden.template.items[3].hidden)
        assertFalse(library.templates.first().items.first().hidden)
        val manual = sunday.applyCards(template, null)
        assertFalse(manual.layout.custom.first().hidden)
        assertEquals("提示", manual.layout.custom.first().text)
        assertEquals(manual, bindCards(manual, manual, raw, null))
        val monday = Day(date.plusDays(1))
        val bound = bindCards(monday, monday, raw, null)
        assertTrue(bound.layout.items[1].hidden)
        assertFalse(bound.layout.custom.first().hidden)
        assertEquals("提示", bound.layout.custom.first().text)
        assertEquals("1235", weekly.toggleDay(2).days)
        assertEquals("15", weekly.toggleDay(3).days)
        for (invalid in listOf("321", "99", "0", "12x", "113", "1 2")) {
            val definition = template.obj()
            definition.getJSONArray("items").getJSONObject(0).put("days", invalid)
            assertTrue(runCatching { CardTemplate.importDefinition(definition.toString()) }.isFailure)
        }
    }

    @Test fun unfinishedFallsBackToSeedAndRejectsConflictingValueRecords() {
        val item = CardSpec("c-todo", "待办", kind = "check", carry = "unfinished", seed = "- [ ] 例行检查")
        val template = CardTemplate("weekly", "周期", 1, listOf(item))
        val prior = Day(date.minusDays(1), cards = CardSnapshot(template, mapOf(item.id to "- [x] 已完成")).encode())
        val bound = empty.applyCards(template, prior)
        assertEquals(item.seed, bound.layout.custom.single().text)
        val cleared = CardSnapshot.parse(bound.cards).edit(bound, item.id, "")
        assertEquals("", cleared.applyCards(template, prior).layout.custom.single().text)
        val invalid = org.json.JSONObject(bound.cards)
        invalid.getJSONArray("values").put(json("id" to item.id, "text" to "重复"))
        assertTrue(runCatching { CardSnapshot.parse(invalid.toString()) }.isFailure)
    }

    @Test fun dragUsesMeasuredPositionsAndRetainsStableIds() {
        val draft = simple.copy(items = listOf(builtInCard(4), builtInCard(2), builtInCard(7)))
        val centers = mapOf("4" to 10f, "2" to 130f, "7" to 400f)
        assertEquals(draft, draft.drop(0, 40f, centers))
        assertEquals(draft.move(0, 1), draft.drop(0, 110f, centers))
        val bottom = draft.drop(0, 900f, centers)
        assertEquals(listOf("2", "7", "4"), bottom.items.map { it.id })
        assertEquals(draft, bottom.drop(2, -900f, mapOf("2" to 10f, "7" to 150f, "4" to 360f)))
        assertEquals(draft, draft.drop(2, -100f, emptyMap()))
    }

    @Test fun mergedLimitRejectsInsteadOfDroppingData() {
        val maximum = simple.copy(items = List(64) { CardSpec("c-$it", "项目$it") })
        assertTrue(runCatching { empty.edit(4, "原文").applyCards(maximum, null) }.isFailure)
        val full = empty.applyCards(maximum, null)
        assertTrue(runCatching { full.applyCards(simple, null) }.isFailure)
        assertTrue(runCatching { CardSnapshot.parse(full.cards).edit(full, "c-1", "a".repeat(262144)) }.isFailure)
    }
}
