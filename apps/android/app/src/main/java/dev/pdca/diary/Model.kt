package dev.pdca.diary

import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate
import java.util.UUID

val sections = listOf("P · 计划", "D · 执行", "C · 检查", "A · 改进", "随笔")
val displayOrder = listOf(4, 0, 1, 2, 3)
fun id() = UUID.randomUUID().toString()
fun json(vararg pairs: Pair<String, Any?>) = JSONObject().apply {
    for ((k, v) in pairs) put(k, when (v) {
        null -> JSONObject.NULL
        is List<*> -> JSONArray(v)
        else -> v
    })
}
fun JSONArray.strings() = List(length()) { get(it) as String }
fun JSONObject.list(key: String) = optJSONArray(key)?.strings().orEmpty()
fun <T> List<T>.changed(i: Int, value: T) = toMutableList().also { it[i] = value }.toList()

data class Day(
    val date: LocalDate,
    val fields: List<String> = List(5) { "" },
    val score: Int? = null,
    val manual: Boolean = false,
    val mood: String = "",
    val tags: List<String> = emptyList(),
    val favorite: Boolean = false,
    val photos: List<String> = emptyList(),
    val weather: String = "",
    val removed: Boolean = false,
    val incoming: List<Incoming> = emptyList(),
    val inherited: String? = null
) {
    fun edit(index: Int, text: String) = copy(fields = fields.changed(index, text), manual = manual || index == 0,
        incoming = if (index == 0) emptyList() else incoming, inherited = if (index == 0) null else inherited)
    fun recorded() = !removed && (score != null || mood.isNotBlank() || tags.isNotEmpty() || favorite ||
        photos.isNotEmpty() || fields.drop(if (manual) 0 else 1).any { it.isNotBlank() })
    fun obj() = json("day" to date.toString(), "fields" to fields, "score" to (score ?: 0),
        "scored" to (score != null), "manualPlan" to manual, "mood" to mood, "tags" to tags,
        "favorite" to favorite, "photos" to photos, "weather" to weather, "removed" to removed).apply {
        if (incoming.isNotEmpty()) {
            put("inherited", inherited.orEmpty())
            put("incoming", JSONArray(incoming.map { json("source" to it.source.toString(), "raw" to it.raw) }))
        }
    }
    companion object {
        fun parse(o: JSONObject): Day {
            val date = LocalDate.parse(o.getString("day"))
            require(date.year in 1..9999 && date.toString() == o.get("day"))
            require(o.get("manualPlan") is Boolean)
            for (flag in listOf("scored", "favorite", "removed")) require(!o.has(flag) || o.get(flag) is Boolean)
            for (field in listOf("tags", "photos", "incoming")) require(!o.has(field) || o.get(field) is JSONArray)
            for (field in listOf("mood", "weather")) require(!o.has(field) || o.get(field) is String)
            val fields = o.getJSONArray("fields").strings().let { if (it.size == 4) it + "" else it }
            require(fields.size == 5)
            val value = o.optInt("score", 0)
            require(value in 0..100 && (value == 0 || o.optBoolean("scored", true)))
            if (o.has("score")) require((o.get("score") as? Number)?.toDouble() == value.toDouble())
            val links = o.optJSONArray("incoming") ?: JSONArray()
            val incoming = List(links.length()) {
                val item = links.getJSONObject(it)
                Incoming(LocalDate.parse(item.getString("source")), item.getString("raw")).also { link ->
                    require(link.source < date && link.task?.due == date)
                }
            }
            val base = if (incoming.isEmpty()) null else o.getString("inherited")
            if (base != null) require(mergeTasks(base, incoming) == fields[0])
            return Day(date, fields, value.takeIf { o.optBoolean("scored", value != 0) },
                o.getBoolean("manualPlan"), o.optString("mood"), o.list("tags"), o.optBoolean("favorite"),
                o.list("photos"), o.optString("weather"), o.optBoolean("removed"), incoming, base)
        }
    }
}

data class Incoming(val source: LocalDate, val raw: String) {
    val task get() = Task.parse(raw)
}
data class Task(val state: String, val text: String, val count: Int, val due: LocalDate?) {
    fun line(status: String = state, until: LocalDate? = due): String {
        val n = (count - (if (state == ">") 1 else 0)).coerceAtLeast(0) + if (status == ">") 1 else 0
        return "- [$status] $text" + (if (n > 0) " 〔延期${n}次〕" else "") +
            if (status == ">" && until != null) " 〔延期至 $until〕" else ""
    }
    companion object {
        private val pattern = Regex("""- \[([ xX>\-])]\s+(.+?)(?: 〔延期(\d+)次〕)?(?: 〔延期至 (\d{4}-\d\d-\d\d)〕)?""")
        fun parse(raw: String): Task? {
            val (state, text, count, due) = pattern.matchEntire(raw.trim())?.destructured ?: return null
            return Task(state.lowercase(), text, count.toIntOrNull() ?: 0,
                if (state == ">") runCatching { LocalDate.parse(due) }.getOrNull() else null)
        }
    }
}
fun mergeTasks(base: String, links: List<Incoming>): String {
    val taken = base.lines().mapNotNull { Task.parse(it)?.text }.toMutableSet()
    return buildString {
        append(base)
        for (link in links) {
            val task = link.task ?: continue
            if (!taken.add(task.text)) continue
            if (isNotEmpty() && last() != '\n') append('\n')
            append(task.line(" ").replace(Regex(""" 〔延期\d+次〕$"""), "") +
                if (task.count > 0) " 〔延期${task.count}次〕" else "")
        }
    }
}

fun resolveDays(raw: List<Day>): Map<LocalDate, Day> {
    val days = raw.associateBy { it.date }
    val delayed = mutableMapOf<LocalDate, MutableList<Incoming>>()
    for (day in raw.sortedByDescending { it.date }) {
        if (day.removed || !day.manual) continue
        for (line in day.fields[0].lines()) {
            val due = Task.parse(line)?.due ?: continue
            if (due > day.date) delayed.getOrPut(due) { mutableListOf() }.add(Incoming(day.date, line))
        }
    }
    return days.mapValues { (date, day) ->
        if (day.removed || day.manual) day else {
            val prior = days[date.minusDays(1)]
            val base = if (prior?.removed == true) "" else prior?.fields?.get(3)?.takeIf { it.isNotBlank() }
                ?: day.inherited ?: day.fields[0]
            val links = (delayed[date].orEmpty() + day.incoming.filter {
                days[it.source]?.let { d -> !d.manual && !d.removed } ?: true
            }).distinctBy { it.task?.text }
            day.copy(fields = day.fields.changed(0, mergeTasks(base, links)), incoming = links,
                inherited = if (links.isEmpty()) null else base)
        }
    }
}
