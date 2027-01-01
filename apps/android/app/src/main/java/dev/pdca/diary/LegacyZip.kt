package dev.pdca.diary

import java.io.BufferedReader
import java.time.LocalDate
import java.util.zip.CRC32
import java.util.zip.CheckedInputStream
import java.util.zip.ZipFile

private fun String.unescapeDiary() = replace("&#8212;", "—").replace("&gt;", ">").replace("&lt;", "<").replace("&amp;", "&")

// Read only the historical diary grammar. Never render HTML or follow links.
private fun BufferedReader.until(end: String, limit: Int = 1_500_000): String {
    val result = StringBuilder()
    while (result.length < limit) {
        val n = read()
        require(n >= 0) { "旧版归档不完整" }
        result.append(n.toChar())
        if (n == end.last().code && result.endsWith(end)) return result.substring(0, result.length - end.length)
    }
    throw IllegalArgumentException("旧版归档字段过长")
}

private fun BufferedReader.image(media: Media, name: String) {
    val block = StringBuilder()
    var part = 0
    while (true) {
        val n = read()
        require(n >= 0)
        val final = n == '"'.code
        if (final || block.length == CHUNK / 3 * 4) {
            require(block.isNotEmpty() && block.length % 4 == 0 && part < 2730)
            val bytes = Secrets.decode(block.toString())
            require(Secrets.encode(bytes) == block.toString() && (final || bytes.size == CHUNK))
            media.write(name, part++, bytes)
            block.clear()
        }
        if (final) { require(read() == '>'.code); return }
        block.append(n.toChar())
    }
}

fun readLegacy(zip: ZipFile, media: Media): Library {
    val item = requireNotNull(zip.getEntry("index.html"))
    require(item.size in 1..0xffffffffL)
    val crc = CRC32()
    val library = Library()
    val begin = Regex("""<h2>(\d{4}-\d\d-\d\d)</h2><small>([^<]*)</small>(?:<p( data-scored="1")?>每日分数：(?:(\d{1,3}) 分|未评分)</p>)?""")
    val field = Regex("""([^<]+)</h3>(<small>来自前一天的改进</small>)?<p>([^<]*)""")
    CheckedInputStream(zip.getInputStream(item), crc).bufferedReader().use { reader ->
        val header = reader.until("<article>")
        require(header.startsWith("<!doctype html>") && "<title>PDCA 日记</title>" in header)
        val total = header.substringAfterLast(" · ").removeSuffix(" 天</small>").toInt()
        require(total in 1..100000)
        repeat(total) { index ->
            if (index > 0) require(reader.until("<article>").isEmpty())
            val match = requireNotNull(begin.matchEntire(reader.until("<h3>"))).groupValues
            val score = match[4].toIntOrNull() ?: 0
            var day = Day(LocalDate.parse(match[1]), score = score.takeIf { it > 0 || match[3].isNotBlank() },
                weather = match[2].unescapeDiary())
            val order = mutableListOf<Int>()
            var tag = "<h3>"
            while (tag != "</article>") {
                when (tag) {
                    "<h3>" -> {
                        val m = requireNotNull(field.matchEntire(reader.until("</p>"))).groupValues
                        val section = sections.indexOf(m[1])
                        require(section in 0..4 && section !in order)
                        order.add(section)
                        val text = if (m[3] == "—") "" else m[3].unescapeDiary()
                        day = day.copy(fields = day.fields.changed(section, text),
                            manual = if (section == 0) m[2].isEmpty() && text.isNotEmpty() else day.manual)
                    }
                    "<img " -> {
                        require(reader.until(",", 2048).matches(Regex("""[^>]*src="data:image/[a-z0-9]+;base64""")))
                        val name = "${order.last()}_${id()}"
                        reader.image(media, name)
                        day = day.copy(photos = day.photos + name)
                    }
                    "<small>" -> {
                        require(reader.until("</small>") in listOf("原图不可用","原图为空"))
                        library.missing++
                    }
                    else -> error("旧版归档格式不匹配")
                }
                require(reader.read() == '<'.code)
                val first = reader.read().toChar()
                tag = if (first == 'i') {
                    require(reader.until(" ", 4) == "mg")
                    "<img "
                } else "<" + first + reader.until(">", 12) + ">"
            }
            require(order in listOf(listOf(0,1,2,3),listOf(0,1,2,3,4),listOf(4,0,1,2,3)))
            library.add(library.record(day)) { it }
        }
        require(reader.until("</body></html>").isEmpty() && reader.read() == -1 && crc.value == item.crc)
    }
    return library
}
