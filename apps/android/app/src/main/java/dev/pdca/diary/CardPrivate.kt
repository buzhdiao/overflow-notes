package dev.pdca.diary

import org.json.JSONObject
import org.json.JSONTokener

private const val PRIVATE_PREFIX = "PDCA-PRIVATE-CARDS:1\n"

internal data class PrivateTextCard(val title: String, val text: String)

internal data class PrivateBody(val body: String, val items: List<PrivateTextCard> = emptyList()) {
    // The entire string is passed to Secrets.seal using the existing private diary identity.
    fun encoded(): String = if (items.isEmpty() && !body.startsWith(PRIVATE_PREFIX)) body else PRIVATE_PREFIX + json(
        "body" to body,
        "items" to items.map { json("title" to it.title, "text" to it.text) }
    ).toString()

    fun preview() = (listOf(body) + items.map { it.title + "\n" + it.text })
        .filter { it.isNotEmpty() }.joinToString("\n\n")

    fun move(index: Int, delta: Int): PrivateBody {
        val target = index + delta
        if (target !in items.indices) return this
        return copy(items = items.toMutableList().apply { add(target, removeAt(index)) })
    }

    companion object {
        fun decode(raw: String): PrivateBody {
            if (!raw.startsWith(PRIVATE_PREFIX)) return PrivateBody(raw)
            return runCatching {
                val reader = JSONTokener(raw.removePrefix(PRIVATE_PREFIX))
                val record = reader.nextValue() as JSONObject
                require(reader.nextClean() == '\u0000' && record.length() == 2)
                val cards = record.getJSONArray("items")
                PrivateBody(record.get("body") as String, List(cards.length()) { i ->
                    val card = cards.getJSONObject(i)
                    require(card.length() == 2)
                    PrivateTextCard(card.get("title") as String, card.get("text") as String)
                })
            }.getOrElse { PrivateBody(raw) }
        }
    }
}
