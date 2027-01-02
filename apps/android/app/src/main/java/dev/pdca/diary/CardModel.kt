package dev.pdca.diary

import org.json.JSONArray
import org.json.JSONObject
import org.json.JSONTokener
import java.time.LocalDate

internal val cardKinds = linkedMapOf(
    "text" to "文本", "check" to "清单", "number" to "数字", "rating" to "评分",
    "habit" to "习惯", "time" to "时间", "progress" to "进度", "question" to "问答",
    "mood" to "心情", "table" to "表格", "link" to "链接", "photo" to "图片"
)
internal val numericKinds = setOf("number", "rating", "progress", "habit")
internal val spokenKinds = setOf("text", "check", "question", "mood", "table", "link")

internal data class CardSpec(
    val id: String, val title: String, val kind: String = "text",
    val hint: String = "", val icon: String = "", val group: String = "", val unit: String = "",
    val seed: String = "", val color: String = "default", val height: String = "normal",
    val carry: String = "", val hidden: Boolean = false, val collapsed: Boolean = false,
    val stats: Boolean = false, val days: String = ""
) {
    init {
        require(days.all { it in '1'..'7' } && days.zipWithNext().all { it.first < it.second })
    }
    fun toggleDay(day: Int): CardSpec {
        require(day in 1..7)
        val digit = day.digitToChar()
        val result = if (digit in days) days.filterNot { it == digit } else (days + digit).toList().sorted().joinToString("")
        return copy(days = if (result.length == 7) "" else result)
    }
    val builtin get() = id.toIntOrNull()?.takeIf { it in sections.indices }
    val label get() = listOf(icon, title).filter { it.isNotBlank() }.joinToString(" ")
    fun obj() = json("id" to id, "title" to title, "kind" to kind).apply {
        for ((k,v) in listOf("hint" to hint, "icon" to icon, "group" to group, "unit" to unit,
            "seed" to seed, "color" to color, "height" to height, "carry" to carry, "days" to days)) {
            if (v.isNotEmpty()) put(k, v)
        }
        if (hidden) put("hidden", true)
        if (collapsed) put("collapsed", true)
        if (stats) put("stats", true)
    }

    companion object {
        fun parse(o: JSONObject) = CardSpec(o.getString("id"), o.getString("title"), o.getString("kind"),
            o.optString("hint"), o.optString("icon"), o.optString("group"), o.optString("unit"),
            o.optString("seed"), o.optString("color", "default"), o.optString("height", "normal"),
            o.optString("carry"), o.optBoolean("hidden"), o.optBoolean("collapsed"), o.optBoolean("stats"),
            if (o.has("days")) o.get("days") as String else "")
    }
}

private fun JSONArray.objects() = List(length()) { getJSONObject(it) }

internal data class CardTemplate(val id: String, val name: String, val version: Int, val items: List<CardSpec>) {
    fun obj() = json("id" to id, "name" to name, "version" to version, "items" to items.map { it.obj() })
    fun automatic(day: LocalDate): CardTemplate {
        val weekday = day.dayOfWeek.value.digitToChar()
        return copy(items = items.map {
            if (it.days.isNotEmpty() && weekday !in it.days) it.copy(hidden = true) else it
        })
    }

    fun duplicate() = copy(id = dev.pdca.diary.id(), name = name.take(55) + " 副本", version = 1)
    fun addGroup(group: List<CardSpec>): CardTemplate {
        val existing = items.map { it.id }.toSet()
        val additions = group.filterNot { it.id in existing }
        require(additions.isNotEmpty()) { "组合中的卡片已全部添加" }
        require(items.size + additions.size <= 64) { "模板最多容纳 64 张卡片" }
        return copy(items = items + additions)
    }

    // 组合内部顺序保持不变，空组名表示独立卡片。
    fun move(index: Int, delta: Int, wholeGroup: Boolean = false): CardTemplate {
        val group = items[index].group
        val selected = if (wholeGroup && group.isNotBlank()) items.filter { it.group == group } else listOf(items[index])
        val rest = (items - selected.toSet()).toMutableList()
        var position = (items.indexOf(selected.first()) + delta).coerceIn(0, rest.size)
        if (wholeGroup) {
            val next = rest.getOrNull(if (delta < 0) position else position - 1)?.group
            if (!next.isNullOrBlank()) {
                while (delta < 0 && rest.getOrNull(position - 1)?.group == next) position--
                while (delta > 0 && rest.getOrNull(position)?.group == next) position++
            }
        }
        rest.addAll(position, selected)
        return copy(items = rest)
    }

    companion object {
        fun parse(o: JSONObject) = CardTemplate(o.getString("id"), o.getString("name"), o.getInt("version"),
            o.getJSONArray("items").objects().map { CardSpec.parse(it) })
        fun importDefinition(raw: String): CardTemplate {
            require(raw.length <= 256 * 1024)
            val reader = JSONTokener(raw)
            val o = reader.nextValue() as JSONObject
            require(reader.nextClean() == '\u0000' && !o.has("values"))
            validateCards(json("v" to 1, "template" to o, "values" to JSONArray()).toString())
            val template = parse(o)
            // Validate default numeric values with the same contract as a daily entry.
            val defaults = template.items.filter { it.builtin == null && it.seed.isNotEmpty() }
                .associate { it.id to it.seed }
            if (defaults.isNotEmpty()) CardSnapshot(template, defaults).encode()
            return template
        }
    }
}

internal data class CardSnapshot(
    val template: CardTemplate,
    val values: Map<String, String> = emptyMap(),
    val attachments: Map<Int, String> = emptyMap()
) {
    fun encode(): String = json("v" to 1, "template" to template.obj(),
        "values" to values.map { json("id" to it.key, "text" to it.value) }).apply {
        if (attachments.isNotEmpty()) put("attachments",
            JSONArray(attachments.map { json("index" to it.key, "id" to it.value) }))
    }.toString().also(::validateCards)

    fun edit(day: Day, id: String, text: String): Day {
        require(template.items.any { it.id == id && it.builtin == null })
        return day.copy(cards = copy(values = values + (id to text)).encode())
    }

    companion object {
        fun parse(raw: String): CardSnapshot {
            if (raw.isEmpty()) return CardSnapshot(cardPresets.first())
            validateCards(raw)
            val o = JSONObject(raw)
            return CardSnapshot(CardTemplate.parse(o.getJSONObject("template")),
                o.getJSONArray("values").objects().associate { it.getString("id") to it.getString("text") },
                o.optJSONArray("attachments")?.objects().orEmpty().associate { it.getInt("index") to it.getString("id") })
        }
    }
}

internal fun builtInCard(index: Int) = CardSpec(index.toString(), sections[index])

internal val cardPresets by lazy {
    val journal = builtInCard(4)
    val reflection = (5..7).map(::builtInCard)
    listOf(
        CardTemplate("daily", "标准 PDCA", 1, displayOrder.map(::builtInCard)),
        CardTemplate("simple", "极简日记", 1, listOf(journal)),
        CardTemplate("work", "工作管理", 1, (0..3).map(::builtInCard) + listOf(
            CardSpec("c-check", "待办", "check", group = "工作", carry = "unfinished"),
            CardSpec("c-progress", "进度", "progress", group = "工作", unit = "%", stats = true))),
        CardTemplate("growth", "个人成长", 1, reflection +
            CardSpec("c-reading", "阅读", "number", unit = "分钟", stats = true)),
        CardTemplate("life", "生活记录", 1, listOf(journal,
            CardSpec("c-mood", "心情", "mood"),
            CardSpec("c-exercise", "运动", "habit", group = "健康", stats = true),
            CardSpec("c-water", "饮水", "number", group = "健康", unit = "ml", stats = true))),
        CardTemplate("night", "睡前复盘", 1, listOf(journal) + reflection + listOf(
            CardSpec("c-sleep", "睡眠", "number", group = "状态", unit = "小时", stats = true),
            CardSpec("c-energy", "精力", "number", group = "状态", unit = "分", stats = true)))
    )
}

internal data class CardLibrary(
    val templates: List<CardTemplate> = emptyList(),
    val defaultId: String = "", val weekday: String = "", val weekend: String = "",
    val monthEnd: String = "", val dates: Map<LocalDate, String> = emptyMap()
) {
    val choices get() = cardPresets.filterNot { preset -> templates.any { it.id == preset.id } } + templates
    fun select(day: LocalDate): CardTemplate {
        val rules = listOf(dates[day], monthEnd.takeIf { day.dayOfMonth == day.lengthOfMonth() },
            if (day.dayOfWeek.value >= 6) weekend else weekday, defaultId)
        return rules.firstNotNullOfOrNull { key -> choices.find { it.id == key } } ?: cardPresets.first()
    }
    fun save(template: CardTemplate): CardLibrary {
        val old = templates.find { it.id == template.id }
        val next = when {
            old != null -> template.copy(version = Math.addExact(old.version, 1))
            cardPresets.any { it.id == template.id } -> template.copy(id = id(), version = 1)
            else -> template
        }
        CardTemplate.importDefinition(next.obj().toString())
        return copy(templates = templates.filterNot { it.id == next.id } + next)
    }
    fun remove(key: String) = copy(templates = templates.filterNot { it.id == key },
        defaultId = defaultId.takeUnless { it == key }.orEmpty(), weekday = weekday.takeUnless { it == key }.orEmpty(),
        weekend = weekend.takeUnless { it == key }.orEmpty(), monthEnd = monthEnd.takeUnless { it == key }.orEmpty(),
        dates = dates.filterValues { it != key })
    fun encode() = json("v" to 1, "templates" to choices.map { it.obj() }, "defaultId" to defaultId,
        "weekday" to weekday, "weekend" to weekend, "monthEnd" to monthEnd,
        "dates" to dates.map { json("day" to it.key.toString(), "id" to it.value) }).toString()

    companion object {
        fun parse(raw: String): CardLibrary {
            if (raw.isEmpty()) return CardLibrary()
            val o = JSONObject(raw)
            require(o.getInt("v") == 1)
            val all = o.getJSONArray("templates").objects().map { CardTemplate.importDefinition(it.toString()) }
            require(all.distinctBy { it.id }.size == all.size)
            val templates = all.filterNot { it in cardPresets }
            val library = CardLibrary(templates, o.optString("defaultId"), o.optString("weekday"),
                o.optString("weekend"), o.optString("monthEnd"), o.getJSONArray("dates").objects()
                    .associate { LocalDate.parse(it.getString("day")) to it.getString("id") })
            val ids = library.choices.map { it.id }.toSet()
            require(listOf(library.defaultId, library.weekday, library.weekend, library.monthEnd).all { it.isEmpty() || it in ids })
            require(library.dates.size == o.getJSONArray("dates").length() && library.dates.values.all { it in ids })
            return library
        }
    }
}

internal fun yesterdayText(item: CardSpec, day: Day?): String {
    if (day == null || day.removed) return ""
    return item.builtin?.let { day.fields[it] }
        ?: day.layout.custom.find { it.id == item.id && it.kind == item.kind }?.text.orEmpty()
}

private fun initialText(item: CardSpec, yesterday: Day?): String {
    val prior = if (item.carry in listOf("copy", "unfinished")) yesterdayText(item, yesterday) else ""
    val inherited = if (item.carry == "unfinished") {
        prior.lines().filter { Task.parse(it)?.state == " " }.joinToString("\n")
    } else prior
    return inherited.ifEmpty { item.seed }
}

// 旧版内置字段与照片始终保留原索引。丢失的自定义卡片保存在快照末尾。
internal fun Day.applyCards(target: CardTemplate, yesterday: Day?, initialize: Boolean = true): Day {
    val previous = CardSnapshot.parse(cards)
    val included = target.items.map { it.id }.toSet()
    val old = previous.template.items.associateBy { it.id }
    val builtInPhotos = photos.filterIndexed { index, _ -> index !in previous.attachments }
    val extra = (previous.template.items + displayOrder.map(::builtInCard)).distinctBy { it.id }.filter { item ->
        val index = item.builtin
        item.id !in included && (index == null || fields[index].isNotEmpty() || builtInPhotos.any { it.startsWith("${index}_") })
    }.map { it.copy(hidden = true) }
    require(target.items.size + extra.size <= 64) { "保留原内容后超过 64 张卡片，请减少新增卡片" }
    val values = previous.values.toMutableMap()
    var result = this
    for (item in target.items) {
        val existing = old[item.id]
        require(existing == null || existing.kind == item.kind) { "卡片类型冲突，请复制为新卡片" }
        val index = item.builtin
        if (!initialize || item.hidden || (index != null && cards.isNotEmpty() && existing != null)) continue
        if (index != null && (fields[index].isNotEmpty() || (index == 0 && manual))) continue
        val initial = initialText(item, yesterday)
        if (initial.isEmpty()) continue
        if (index == null) values.putIfAbsent(item.id, initial) else result = result.edit(index, initial)
    }
    return result.copy(cards = CardSnapshot(target.copy(items = target.items + extra), values, previous.attachments).encode())
}

internal fun Day.canBindCards() = cards.isEmpty() && !recorded() && !manual && !removed &&
    fields.drop(1).all { it.isEmpty() }

fun bindCards(before: Day, edited: Day, library: String, yesterday: Day?): Day {
    if (!before.canBindCards() || edited.cards.isNotEmpty() || edited.removed) return edited
    val target = CardLibrary.parse(library).select(edited.date).automatic(edited.date)
    val bound = edited.applyCards(target, yesterday)
    return bound.copy(fields = bound.fields.mapIndexed { i, text ->
        if (before.fields[i] != edited.fields[i]) edited.fields[i] else text
    })
}

fun appendCardVoice(day: Day, cardId: String, text: String): Day {
    val cards = CardSnapshot.parse(day.cards)
    val item = cards.template.items.single { it.id == cardId }
    require(item.kind in spokenKinds && item.builtin == null)
    val append = if (item.kind == "check") "- [ ] $text" else text
    return cards.edit(day, cardId, listOf(cards.values[cardId].orEmpty(), append).filter { it.isNotBlank() }.joinToString("\n"))
}


// Quick entries can target an omitted built-in field. Keep the original field ID and make it reachable.
internal fun Day.revealField(index: Int, value: String? = null): Day {
    val edited = if (value == null) this else edit(index, value)
    if (cards.isEmpty()) return edited
    val snapshot = CardSnapshot.parse(cards)
    val items = snapshot.template.items
    val existing = items.indexOfFirst { it.builtin == index }
    val next = when {
        existing < 0 -> items + builtInCard(index)
        items[existing].hidden -> items.changed(existing, items[existing].copy(hidden = false))
        else -> return edited
    }
    return edited.copy(cards = snapshot.copy(template = snapshot.template.copy(items = next)).encode())
}

internal fun Day.reassignCardPhoto(name: String, owner: String?): Day {
    val index = photos.indexOf(name)
    require(index >= 0 && name.startsWith("4_"))
    val state = CardSnapshot.parse(cards)
    val updated = if (owner == null) state.attachments - index else state.attachments + (index to owner)
    val day = copy(cards = state.copy(attachments = updated).encode())
    return if (owner == null) day.revealField(4) else day
}

internal fun Day.photosFor(item: CardSpec): List<String> = photos.filterIndexed { index, name ->
    val owner = layout.attachments[index]
    if (item.builtin == null) owner == item.id else owner == null && name.startsWith(item.id + "_")
}

/** Use actual card centers so long titles and group headers do not distort the drop position. */
internal fun CardTemplate.drop(index: Int, distance: Float, centers: Map<String, Float>): CardTemplate {
    val origin = centers[items[index].id] ?: return this
    val target = items.indices.minByOrNull { i ->
        centers[items[i].id]?.let { kotlin.math.abs(it - origin - distance) } ?: Float.MAX_VALUE
    } ?: return this
    return if (target == index) this else move(index, target - index)
}
