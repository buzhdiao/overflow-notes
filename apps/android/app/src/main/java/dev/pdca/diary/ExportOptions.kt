package dev.pdca.diary

import org.json.JSONArray
import org.json.JSONObject

data class ZipOptions(
    val photos: Boolean = true, val stripExif: Boolean = false, val weather: Boolean = true, val location: Boolean = true,
    val tags: Boolean = true, val mood: Boolean = true, val score: Boolean = true,
    val favorite: Boolean = true, val cards: Boolean = true,
    val sections: List<Boolean> = List(8) { true }
)

// Both JSON and HTML come from the same sanitized records. Never mutate the saved day.
internal fun Library.forExport(o: ZipOptions): Library {
    val result = Library()
    for (day in days) {
        val stamp = day.date.toString()
        val observation = weather[stamp]
        val description = when {
            !o.weather -> ""
            !o.location -> observation?.optString("summary").orEmpty()
            else -> day.weather
        }
        if (observation != null && o.weather && o.location) result.weather[stamp] = observation
        val hidePlan = !o.sections[0] || !day.manual && !o.sections[3]
        val kept = day.keepPhotos(day.photos.filterIndexed { index, name ->
            o.photos && if (index in day.layout.attachments) o.cards else o.sections[name.first().digitToInt()]
        })
        val cards = when {
            !o.cards -> ""
            kept.cards.isEmpty() || o.sections.all { it } -> kept.cards
            else -> JSONObject(kept.cards).apply {
                val template = getJSONObject("template")
                val items = template.getJSONArray("items")
                val kept = JSONArray()
                for (i in 0 until items.length()) {
                    val item = items.getJSONObject(i)
                    val index = item.getString("id").toIntOrNull()
                    if (index == null || o.sections[index]) kept.put(item)
                }
                template.put("items", kept)
            }.toString()
        }
        result.days.add(day.copy(
            fields = day.fields.mapIndexed { i, text -> if (!o.sections[i] || i == 0 && hidePlan) "" else text },
            manual = !o.sections[0] || day.manual,
            incoming = if (hidePlan) emptyList() else day.incoming,
            inherited = if (hidePlan) null else day.inherited,
            score = day.score.takeIf { o.score }, mood = if (o.mood) day.mood else "",
            tags = if (o.tags) day.tags else emptyList(), favorite = o.favorite && day.favorite,
            photos = kept.photos,
            weather = description, cards = cards))
    }
    return result
}
