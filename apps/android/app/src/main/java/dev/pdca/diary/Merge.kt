package dev.pdca.diary

import java.security.MessageDigest
import java.time.LocalDate

data class MergeOptions(
    val text: Boolean = false,
    val score: Boolean = false,
    val metadata: Boolean = false,
    val photos: Boolean = false,
    val removed: Boolean = false,
    val diaries: Boolean = true,
    val reviews: Boolean = true,
    val privateDiary: Boolean = true,
    val notebooks: Boolean = true,
    val bookName: String = "",
    val startDay: LocalDate? = null,
    val endDay: LocalDate? = null
) {
    fun includes(day: LocalDate) = (startDay == null || day >= startDay) && (endDay == null || day <= endDay)
}

fun Media.fingerprint(name: String): String {
    val digest = MessageDigest.getInstance("SHA-256")
    var part = 0
    while (true) {
        val bytes = read(name, part) ?: break
        digest.update(bytes)
        part++
    }
    require(part > 0) { "图片缺失" }
    return name.first() + Secrets.encode(digest.digest())
}

fun Media.fillDay(local: Day, incoming: Day, previous: Day, options: MergeOptions): Day {
    if (local.removed) return local
    val seen = if (options.photos) local.photos.mapTo(mutableSetOf()) { fingerprint(it) } else mutableSetOf()
    val takeCards = options.text && local.cards.isEmpty() && incoming.cards.isNotEmpty()
    val extra = incoming.photos.filterIndexed { index, name ->
        options.photos && (takeCards || index !in incoming.layout.attachments) && seen.add(fingerprint(name))
    }
    val cards = if (takeCards) {
        val kept = incoming.keepPhotos(extra)
        kept.withOwners(kept.layout.attachments.mapKeys { it.key + local.photos.size }).cards
    } else local.cards
    val plan = options.text && !local.manual && incoming.manual && previous.fields[3].isBlank() &&
        local.fields[0].isEmpty() && incoming.fields[0].isNotEmpty() && local.incoming.isEmpty()
    return local.copy(
        fields = local.fields.mapIndexed { i, text ->
            if (options.text && text.isEmpty() && (i != 0 || plan)) incoming.fields[i] else text
        },
        cards = cards,
        score = local.score ?: incoming.score.takeIf { options.score },
        mood = if (options.metadata && local.mood.isBlank()) incoming.mood else local.mood,
        favorite = local.favorite || (options.metadata && incoming.favorite),
        tags = if (options.metadata) (local.tags + incoming.tags).distinct() else local.tags,
        photos = local.photos + extra,
        manual = local.manual || plan
    )
}

// Room 在预览结束时回滚完整的试导入，包含临时图片块。
class ImportPreview(val summary: String, val confirm: () -> Unit) : RuntimeException()

// 第二次读取的图片名会重新生成。比较栏目和原图内容，避免把同数量的另一份归档当成预览文件。
fun Library.previewId(media: Media): String {
    val digest = MessageDigest.getInstance("SHA-256")
    fun append(text: String) {
        digest.update(text.toByteArray())
        digest.update(0.toByte())
    }
    days.forEach { day ->
        val normalized = day.copy(photos = day.photos.map { media.fingerprint(it) })
        append(record(normalized).toString())
    }
    for (group in listOf(books, notes, reviews, privateRows)) {
        append(group.size.toString())
        group.forEach { append(it.toString()) }
    }
    return Secrets.encode(digest.digest())
}
