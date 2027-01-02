package dev.pdca.diary

import org.json.JSONObject
import java.time.DayOfWeek
import java.time.LocalDate

internal val reviewKinds = linkedMapOf("week" to "周", "month" to "月", "quarter" to "季度", "year" to "年")

internal fun reviewStart(kind: String, day: LocalDate): LocalDate = when (kind) {
    "week" -> day.with(DayOfWeek.MONDAY)
    "month" -> day.withDayOfMonth(1)
    "quarter" -> LocalDate.of(day.year, (day.monthValue - 1) / 3 * 3 + 1, 1)
    "year" -> day.withDayOfYear(1)
    else -> error("未知复盘周期")
}

internal fun shiftReview(kind: String, start: LocalDate, step: Long): LocalDate = when (kind) {
    "week" -> start.plusWeeks(step)
    "month" -> start.plusMonths(step)
    "quarter" -> start.plusMonths(3L * step)
    "year" -> start.plusYears(step)
    else -> error("未知复盘周期")
}

internal fun reviewFields(row: JSONObject?, previous: JSONObject?): List<String> {
    val fields = row?.list("fields") ?: List(4) { "" }
    if (row?.optInt("manual") == 1 || previous == null) return fields
    return fields.changed(0, previous.list("fields")[3])
}

// The four fields always use their original P/D/C/A indices regardless of display order.
internal data class ReviewSlot(val index: Int, val title: String, val hint: String = "", val collapsed: Boolean = false)

internal data class ReviewLayout(
    val slots: List<ReviewSlot> = List(4) { ReviewSlot(it, sections[it]) },
    val source: String = "",
    val chart: Boolean = false
) {
    fun move(position: Int, step: Int): ReviewLayout {
        val target = position + step
        if (target !in slots.indices) return this
        return copy(slots = slots.toMutableList().apply { add(target, removeAt(position)) })
    }

    fun encode(): String {
        require(slots.map { it.index }.sorted() == listOf(0, 1, 2, 3))
        require(slots.all { it.title.isNotBlank() && it.title.length <= 60 && it.hint.length <= 500 })
        return json("v" to 1, "source" to source, "chart" to chart, "slots" to slots.map {
            json("index" to it.index, "title" to it.title, "hint" to it.hint, "collapsed" to it.collapsed)
        }).toString()
    }

    companion object {
        fun parse(raw: String): ReviewLayout {
            if (raw.isEmpty()) return ReviewLayout()
            val o = JSONObject(raw)
            require(o.getInt("v") == 1)
            val array = o.getJSONArray("slots")
            require(array.length() == 4)
            val slots = List(4) { i ->
                val item = array.getJSONObject(i)
                ReviewSlot(item.getInt("index"), item.getString("title"), item.optString("hint"),
                    item.optBoolean("collapsed"))
            }
            return ReviewLayout(slots, o.optString("source"), o.optBoolean("chart")).also { it.encode() }
        }
    }
}

internal data class ReviewExcerpt(val date: LocalDate, val title: String, val text: String, val photos: List<String>)

internal fun reviewSources(days: List<Day>) = buildMap {
    put("", "收起摘录")
    for (index in 5..7) put(index.toString(), sections[index])
    // Prefer each card's most recent title, while matching older entries by stable identifier.
    for (day in days.filterNot { it.removed }.sortedBy { it.date }) {
        for (card in day.layout.custom) put(card.id, card.title)
    }
}

internal fun reviewExcerpts(days: List<Day>, source: String): List<ReviewExcerpt> {
    if (source.isEmpty()) return emptyList()
    return days.filterNot { it.removed }.sortedByDescending { it.date }.mapNotNull { day ->
        val index = source.toIntOrNull()?.takeIf { it in 5..7 }
        val card = day.layout.custom.firstOrNull { it.id == source }
        if (index == null && card == null) return@mapNotNull null
        val text = when {
            index != null -> day.fields[index]
            card == null || card.text.isBlank() -> ""
            card.kind == "habit" -> if (card.text == "1") "已完成" else "未完成"
            card.kind in listOf("rating", "number", "progress") -> card.text + card.unit
            else -> card.text
        }
        val photos = day.photos.filterIndexed { i, name ->
            if (index != null) name.startsWith("${index}_") else day.layout.attachments[i] == source
        }
        if (text.isBlank() && photos.isEmpty()) null
        else ReviewExcerpt(day.date, if (index != null) day.cardTitle(index) else requireNotNull(card).title, text, photos)
    }
}
