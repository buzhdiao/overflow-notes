package dev.pdca.diary

import org.json.JSONObject

/** Stable IDs, never the order of the visible cards, determine storage and search. */
data class DayField(val id: String, val title: String, val kind: String, val text: String,
                    val unit: String, val stats: Boolean, val hidden: Boolean)
data class DayLayout(val name: String, val id: String, val items: List<DayField>, val attachments: Map<Int, String> = emptyMap()) {
    val custom = items.filter { it.id.startsWith("c-") }
}

private val keyPattern = Regex("[a-zA-Z0-9-]{1,64}")
private val kinds = setOf("text", "check", "number", "rating", "habit", "time", "progress",
    "question", "mood", "table", "link","photo")
private val strings = setOf("id","title","kind","hint","icon","group","unit","seed","color","height","carry","days")
private val flags = setOf("stats","hidden","collapsed")

private fun JSONObject.only(vararg keys: String) = require(keys().asSequence().all { it in keys })
private fun JSONObject.string(key: String) = get(key) as? String ?: error("无效的卡片字段")
private fun JSONObject.label(key: String) = string(key).also { require(it.isNotBlank() && it.length <= 60) }

fun validateCards(raw: String) {
    parseDayLayout(raw)
}

internal fun parseDayLayout(raw: String): DayLayout {
    if (raw.isEmpty()) return DayLayout("", "", emptyList())
    require(raw.length <= 256 * 1024) { "卡片内容过长" }
    val doc = JSONObject(raw)
    doc.only("v","template","values","attachments")
    require((doc.get("v") as? Number)?.toDouble() == 1.0)
    val template = doc.getJSONObject("template")
    template.only("id","name","version","items")
    val id = template.string("id")
    val version = template.get("version") as Number
    require(id.matches(keyPattern) && version.toInt() > 0 && version.toDouble() == version.toInt().toDouble())
    val items = template.getJSONArray("items")
    val values = doc.getJSONArray("values")
    require(items.length() in 0..64 && values.length() <= items.length())
    val texts = mutableMapOf<String, String>()
    for (i in 0 until values.length()) {
        val value = values.getJSONObject(i)
        value.only("id", "text")
        require(texts.put(value.string("id"), value.string("text")) == null)
    }
    val seen = mutableSetOf<String>()
    val fields = List(items.length()) { i ->
        val item = items.getJSONObject(i)
        for (key in item.keys()) {
            require((key in strings && item.get(key) is String) || (key in flags && item.get(key) is Boolean))
        }
        require(item.optString("color", "default") in listOf("default","blue","green","orange","purple"))
        require(item.optString("height", "normal") in listOf("normal","compact","tall"))
        require(item.optString("carry") in listOf("","copy","unfinished","reference"))
        val days = item.optString("days")
        require(days.all { it in '1'..'7' } && days.zipWithNext().all { (a, b) -> a < b })
        val uid = item.string("id")
        val kind = item.string("kind")
        require(seen.add(uid) && kind in kinds)
        val text = if (uid.startsWith("c-")) {
            require(uid.length > 2 && uid.matches(keyPattern))
            texts.remove(uid).orEmpty()
        } else {
            require(uid.length == 1 && uid[0] in '0'..'7' && kind == "text")
            ""
        }
        if (text.isNotEmpty()) when (kind) {
            "habit" -> require(text == "0" || text == "1")
            "number", "progress", "rating" -> {
                require(text.matches(Regex("""-?[0-9]+([.][0-9]+)?""")))
                val n = text.toDouble()
                require(n.isFinite() && (kind == "number" || n in 0.0..100.0))
            }
        }
        DayField(uid, item.label("title"), kind, text, item.optString("unit"),
            item.optBoolean("stats"), item.optBoolean("hidden"))
    }
    require(texts.isEmpty())
    val attachments = mutableMapOf<Int, String>()
    if (doc.has("attachments")) {
        val owners = doc.getJSONArray("attachments")
        for (i in 0 until owners.length()) {
            val ref = owners.getJSONObject(i)
            ref.only("index","id")
            val index = ref.get("index") as Number
            val owner = ref.string("id")
            require(index.toInt() >= 0 && index.toDouble() == index.toInt().toDouble())
            require(owner.startsWith("c-") && owner in seen && attachments.put(index.toInt(), owner) == null)
        }
    }
    return DayLayout(template.label("name"), id, fields, attachments)
}

fun Day.cardTitle(index: Int): String =
    layout.items.firstOrNull { it.id == index.toString() }?.title ?: sections[index]

fun Day.wordCount() = (fields + layout.custom.map { it.text }).sumOf { it.count { c -> !c.isWhitespace() } }

fun Day.photoOwner(name: String): String? = layout.attachments[photos.indexOf(name)]

internal fun Day.withOwners(owners: Map<Int, String>): Day {
    if (owners == layout.attachments) return this
    val snapshot = JSONObject(cards)
    if (owners.isEmpty()) snapshot.remove("attachments")
    else snapshot.put("attachments", org.json.JSONArray(owners.map { (index, key) ->
        json("index" to index, "id" to key)
    }))
    return copy(cards = snapshot.toString())
}

fun Day.keepPhotos(names: List<String>): Day {
    if (photos == names) return this
    val destination = names.withIndex().associate { it.value to it.index }
    val owners = layout.attachments.mapNotNull { (index, key) ->
        destination[photos[index]]?.let { it to key }
    }.toMap()
    return withOwners(owners).copy(photos = names)
}
