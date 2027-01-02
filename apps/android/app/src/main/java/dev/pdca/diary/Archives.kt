package dev.pdca.diary

import org.json.JSONObject
import java.io.*
import java.nio.ByteBuffer
import java.time.LocalDate
import java.util.zip.CRC32
import java.util.zip.ZipFile

const val CHUNK = 192 * 1024
private const val MAX_RECORD = 16 * 1024 * 1024
private const val MAGIC = "PDCA01"

interface Media {
    fun read(name: String, part: Int): ByteArray?
    fun write(name: String, part: Int, data: ByteArray)
}

class Library(
    val days: MutableList<Day> = mutableListOf(),
    val weather: MutableMap<String, JSONObject> = mutableMapOf(),
    val reviews: MutableList<JSONObject> = mutableListOf(),
    val books: MutableList<JSONObject> = mutableListOf(),
    val notes: MutableList<JSONObject> = mutableListOf(),
    val privateRows: MutableList<JSONObject> = mutableListOf()
) {
    var missing = 0
    fun record(d: Day) = json("entry" to d.obj(), "observation" to weather[d.date.toString()])
    fun add(record: JSONObject, photo: (String) -> String) {
        val absent = record.optInt("missing")
        require(absent >= 0 && absent <= Int.MAX_VALUE - missing)
        missing += absent
        val entry = record.getJSONObject("entry")
        require(entry.get("photos") is org.json.JSONArray)
        val day = Day.parse(entry)
        require(day.photos.distinct().size == day.photos.size)
        require(record.isNull("observation") || record.optJSONObject("observation") != null)
        require(!day.removed && (days.lastOrNull()?.date?.let { day.date > it } ?: true))
        days.add(day.copy(photos = day.photos.map(photo)).also { it.checkPhotos() })
        record.optJSONObject("observation")?.let {
            require(it.getString("day") == day.date.toString())
            require(it.getLong("captured") >= 0 && it.optInt("offsetMinutes") in -840..840)
            for (field in listOf("place", "summary", "source")) require(it.get(field) is String)
            if (!it.isNull("temperature")) require(it.getDouble("temperature").isFinite())
            if (it.getString("source") != "手动") {
                require(it.getDouble("latitude") in -90.0..90.0 && it.getDouble("longitude") in -180.0..180.0)
            }
            weather[day.date.toString()] = it
        }
    }
}

private class Records(private val key: ByteArray) {
    private var counter = 0L
    private fun nonce(): ByteArray {
        require(++counter <= 0xffffffffL)
        return ByteBuffer.allocate(12).putInt(0).putLong(counter).array()
    }
    fun write(out: DataOutputStream, data: ByteArray) {
        require(data.size in 1..MAX_RECORD)
        val sealed = Secrets.transform(key, nonce(), MAGIC, data, true)
        out.writeInt(sealed.size)
        out.write(sealed)
    }
    fun read(input: DataInputStream): ByteArray {
        val length = input.readInt()
        require(length in 17..MAX_RECORD + 16)
        val sealed = ByteArray(length).also(input::readFully)
        return Secrets.transform(key, nonce(), MAGIC, sealed, false)
    }
}

private fun Media.eachPart(name: String, emit: (ByteArray) -> Unit) {
    var part = 0
    var previous = CHUNK
    while (true) {
        val block = read(name, part) ?: break
        require(previous == CHUNK && block.size in 1..CHUNK)
        emit(block)
        previous = block.size
        part++
    }
    require(part > 0) { "图片缺失，无法生成完整归档" }
}

fun backup(lib: Library, media: Media, stream: OutputStream, password: String) {
    val out = DataOutputStream(stream.buffered())
    val salt = Secrets.random()
    val key = Secrets.derive(password, salt)
    val records = Records(key)
    fun text(value: Any) = records.write(out, value.toString().toByteArray())
    try {
        out.write(MAGIC.toByteArray())
        out.write(salt)
        text(lib.days.size)
        for (day in lib.days.sortedBy { it.date }) {
            text(lib.record(day))
            for (name in day.photos) {
                media.eachPart(name) { records.write(out, byteArrayOf(1) + it) }
                records.write(out, byteArrayOf(0))
            }
        }
        if (lib.reviews.isNotEmpty()) {
            text("REVIEWS1")
            lib.reviews.forEach(::text)
            text("ENDREVIEWS")
        }
        if (lib.privateRows.isNotEmpty()) {
            text("PRIVATE1")
            lib.privateRows.sortedBy { it.getString("stamp").let { stamp -> if (stamp == "key") "" else stamp } }.forEach(::text)
            text("ENDPRIVATE")
        }
        text("BOOKS1")
        val notes = lib.notes.groupBy { it.getString("book") }
        for (book in lib.books) {
            text(book)
            for (note in notes[book.getString("id")].orEmpty()) {
                text(JSONObject(note.toString()).apply { remove("book") })
            }
            text("NEXT")
        }
        text("END")
        out.flush()
    } finally { key.fill(0) }
}

fun readBackup(stream: InputStream, media: Media, password: String): Library {
    val input = DataInputStream(stream.buffered())
    require(ByteArray(6).also(input::readFully).decodeToString() == MAGIC)
    val key = Secrets.derive(password, ByteArray(32).also(input::readFully))
    val records = Records(key)
    fun text() = records.read(input).decodeToString(throwOnInvalidSequence = true)
    val lib = Library()
    try {
        val count = text().toInt()
        require(count in 0..100000)
        repeat(count) {
            lib.add(JSONObject(text())) { old ->
                require(old.matches(Regex("[0-7]_.+")))
                val name = "${old.first()}_${id()}"
                var part = 0
                var size = CHUNK
                while (true) {
                    val block = records.read(input)
                    if (block.contentEquals(byteArrayOf(0))) break
                    require(block.first() == 1.toByte() && block.size in 2..CHUNK + 1 && size == CHUNK)
                    size = block.size - 1
                    media.write(name, part++, block.copyOfRange(1, block.size))
                }
                require(part > 0)
                name
            }
        }
        var marker = text()
        if (marker == "REVIEWS1") {
            marker = text()
            while (marker != "ENDREVIEWS") {
                val review = JSONObject(marker)
                require(review.getString("kind") in listOf("week", "month", "quarter", "year") && review.list("fields").size == 4)
                val start = LocalDate.parse(review.getString("start"))
                require(review.getInt("manual") in 0..1)
                require(when (review.getString("kind")) {
                    "week" -> start.dayOfWeek.value == 1
                    "month" -> start.dayOfMonth == 1
                    "quarter" -> start.dayOfMonth == 1 && (start.monthValue - 1) % 3 == 0
                    else -> start.dayOfYear == 1
                })
                lib.reviews.add(review)
                marker = text()
            }
            marker = text()
        }
        if (marker == "PRIVATE1") {
            var previous = ""
            marker = text()
            while (marker != "ENDPRIVATE") {
                val row = JSONObject(marker)
                val stamp = row.getString("stamp")
                if (lib.privateRows.isEmpty()) require(stamp == "key" && row.getString("salt").isNotEmpty())
                else {
                    require(stamp > previous && LocalDate.parse(stamp).toString() == stamp)
                    previous = stamp
                }
                require(row.getString("encrypted").isNotEmpty())
                lib.privateRows.add(row)
                marker = text()
            }
            marker = text()
        }
        if (marker == "BOOKS1") {
            marker = text()
            val ids = mutableSetOf<String>()
            val notes = mutableSetOf<String>()
            while (marker != "END") {
                val book = JSONObject(marker)
                val bookId = book.getString("id")
                require(bookId !in setOf("app", PRIVATE) && bookId.isNotBlank() && ids.add(bookId) && book.getString("name").isNotBlank())
                require(book.getString("salt").isEmpty() == book.getString("proof").isEmpty())
                lib.books.add(book)
                marker = text()
                while (marker != "NEXT") {
                    val note = JSONObject(marker)
                    require(note.getString("id").isNotBlank() && notes.add(note.getString("id")))
                    for (name in listOf("content", "title", "tags")) require(note.get(name) is String)
                    for (name in listOf("pinned", "created", "updated")) require(note.get(name) is Number)
                    require(!note.has("deleted"))
                    lib.notes.add(note.put("book", bookId))
                    marker = text()
                }
                marker = text()
            }
        }
        require(marker == "END" && input.read() == -1)
        return lib
    } finally { key.fill(0) }
}

// HarmonyOS ZIP v2 uses an ASCII path, a data descriptor and no extra fields,
// including for uncompressed media. ZipOutputStream cannot emit that combination.
private class PortableZip(private val out: OutputStream) {
    private data class Part(val path: String, val offset: Long, val size: Long, val crc: Long)
    private val index = mutableListOf<Part>()
    private var pos = 0L
    private fun bytes(data: ByteArray) {
        pos += data.size
        require(pos < 0xffffffffL) { "超出 ZIP32 容量，请按月导出" }
        out.write(data)
    }
    private fun word(n: Long) = bytes(byteArrayOf(n.toByte(), (n shr 8).toByte()))
    private fun int(n: Long) { word(n); word(n shr 16) }
    private fun header() { word(20); word(8); word(0); word(0); word(33) }
    fun file(path: String, emit: ((ByteArray) -> Unit) -> Unit) {
        require(index.size < 65534)
        val offset = pos
        int(0x04034b50); header()
        repeat(3) { int(0) }
        word(path.length.toLong()); word(0); bytes(path.toByteArray())
        val crc = CRC32()
        val start = pos
        emit { crc.update(it); bytes(it) }
        val size = pos - start
        int(0x08074b50); int(crc.value); int(size); int(size)
        index.add(Part(path, offset, size, crc.value))
    }
    fun text(path: String, value: String) = file(path) { write ->
        val data = value.toByteArray()
        require(data.size <= MAX_RECORD)
        write(data)
    }
    fun finish() {
        val start = pos
        for (entry in index) {
            int(0x02014b50); word(20); header()
            int(entry.crc); int(entry.size); int(entry.size)
            word(entry.path.length.toLong())
            repeat(4) { word(0) }
            int(0); int(entry.offset); bytes(entry.path.toByteArray())
        }
        val size = pos - start
        int(0x06054b50); int(0); repeat(2) { word(index.size.toLong()) }
        int(size); int(start); word(0)
        out.flush()
    }
}

private fun String.html() = replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
fun exportZip(source: Library, media: Media, output: OutputStream, options: ZipOptions = ZipOptions()) {
    val lib = source.forExport(options)
    require(lib.days.isNotEmpty()) { "没有可导出的日记" }
    val zip = PortableZip(output.buffered())
    val days = lib.days.sortedBy { it.date }
    zip.text("manifest.json", json("format" to "pdca-diary", "version" to 2, "days" to days.map { it.date.toString() }).toString())
    val paths = mutableMapOf<LocalDate, List<String>>()
    for (day in days) {
        val names = day.photos.mapIndexed { i, name ->
            val path = "images/${day.date}-${name.first()}-$i.jpeg"
            zip.file(path) { write ->
                if (options.stripExif) media.cleanJpeg(name, write) else media.eachPart(name, write)
            }
            path
        }
        paths[day.date] = names
        zip.text("diary/${day.date}.json", lib.record(day.copy(photos = names)).toString())
    }
    zip.file("index.html") { write ->
        fun html(s: String) = write(s.toByteArray())
        html("""<!doctype html><html lang="zh"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>PDCA 日记</title><style>body{max-width:44rem;margin:auto;padding:1em;color:#164d45;background:#faf9f3;font:18px/1.7 sans-serif}article{padding:1em;border-bottom:1px solid}p{white-space:pre-wrap;overflow-wrap:anywhere}img{max-width:100%}</style><body>""")
        for (d in days) {
            val weather = lib.weather[d.date.toString()]
            val info = listOf(weather?.optString("place").orEmpty(), weather?.optString("summary") ?: d.weather,
                d.mood, d.tags.joinToString(" · ")).joinToString(" ").html()
            html("<article><h2>${d.date} · ${d.score ?: "未评分"}</h2>$info")
            if (d.cards.isNotEmpty()) html("<p>模板 · ${d.layout.name.html()}</p>")
            val order = (d.layout.items.map { it.id } + displayOrder.map { it.toString() }).distinct()
            val images = paths[d.date].orEmpty()
            for (key in order) {
                val i = key.toIntOrNull()
                if (i == null) {
                    val item = d.layout.custom.first { it.id == key }
                    html("<h3>${item.title.html()}</h3><p>${item.text.html()} ${item.unit.html()}</p>")
                    for ((index, owner) in d.layout.attachments) {
                        if (owner == key) html("<img src=\"${images[index]}\">")
                    }
                    continue
                }
                if (!options.sections[i]) continue
                html("<h3>${d.cardTitle(i).html()}</h3><p>${d.fields[i].html()}</p>")
                images.forEachIndexed { index, path ->
                    if (index !in d.layout.attachments && path.startsWith("images/${d.date}-$i-")) html("<img src=\"$path\">")
                }
            }
            html("</article>")
        }
        html("</body></html>")
    }
    zip.finish()
}

fun readZip(zip: ZipFile, media: Media): Library {
    if (zip.size() == 1) return readLegacy(zip, media)
    val used = mutableSetOf<String>()
    fun consume(path: String, limit: Long, action: (ByteArray) -> Unit) {
        val item = requireNotNull(zip.getEntry(path))
        require(used.add(path) && item.size in 1..limit)
        val crc = CRC32()
        var total = 0L
        zip.getInputStream(item).buffered().use { stream ->
            val block = ByteArray(CHUNK)
            while (true) {
                val size = stream.readNBytesCompat(block)
                if (size == 0) break
                total += size
                require(total <= item.size)
                crc.update(block, 0, size)
                action(block.copyOf(size))
            }
        }
        require(total == item.size && crc.value == item.crc)
    }
    fun obj(path: String): JSONObject {
        val out = ByteArrayOutputStream()
        consume(path, MAX_RECORD.toLong(), out::write)
        return JSONObject(out.toString("UTF-8"))
    }
    val manifest = obj("manifest.json")
    require(manifest.getString("format") == "pdca-diary" && manifest.getInt("version") == 2)
    val lib = Library()
    for (stamp in manifest.list("days")) {
        val date = LocalDate.parse(stamp)
        val record = obj("diary/$date.json")
        require(record.getJSONObject("entry").getString("day") == stamp)
        lib.add(record) { path ->
            require(path.matches(Regex("""images/$date-[0-7]-\d+\.(jpeg|png|gif|bmp|avif|heic|webp)""")))
            val name = "${path[18]}_${id()}"
            var part = 0
            consume(path, 512L * 1024 * 1024) { media.write(name, part++, it) }
            name
        }
    }
    consume("index.html", 0xffffffffL) {}
    require(lib.days.isNotEmpty() && used.size == zip.size())
    return lib
}

fun InputStream.readNBytesCompat(buffer: ByteArray): Int {
    var offset = 0
    while (offset < buffer.size) {
        val size = read(buffer, offset, buffer.size - offset)
        if (size < 0) break
        require(size > 0)
        offset += size
    }
    return offset
}

// Read one encrypted block at a time. JPEG markers and segment lengths can span blocks.
// Keep scan bytes unchanged, including byte stuffing and restart markers in progressive images.
internal fun Media.cleanJpeg(name: String, write: (ByteArray) -> Unit) {
    val message = "清除 EXIF 仅支持完整 JPEG，请取消图片导出或更换图片"
    var block = byteArrayOf()
    var pos = 0
    var part = 0
    fun byte(): Int {
        if (pos == block.size) {
            require(part == 0 || block.size == CHUNK) { message }
            block = requireNotNull(read(name, part++)) { message }
            require(block.size in 1..CHUNK) { message }
            pos = 0
        }
        return block[pos++].toInt() and 255
    }
    fun marker(id: Int) = write(byteArrayOf(0xff.toByte(), id.toByte()))
    require(byte() == 255 && byte() == 0xd8) { message }
    marker(0xd8)
    var scan = false
    var frame = false
    var huffman = false
    var quantized = false
    var entropy = false
    while (true) {
        if (scan) {
            val begin = pos
            while (pos < block.size && block[pos] != 0xff.toByte()) pos++
            if (pos > begin) {
                entropy = true
                write(block.copyOfRange(begin, pos))
            }
            if (pos == block.size) {
                val first = byte()
                if (first != 255) { pos--; continue }
            } else pos++
        } else require(byte() == 255) { message }
        var code = byte()
        while (code == 255) code = byte()
        if (scan && (code == 0 || code in 0xd0..0xd7)) {
            if (code == 0) entropy = true
            marker(code)
            continue
        }
        require(!scan || entropy) { message }
        if (code == 0xd9) {
            require(entropy && pos == block.size && read(name, part) == null) { message }
            marker(code)
            return
        }
        require(code in 0xc0..0xfe && code !in 0xd0..0xd8) { message }
        val length = byte() * 256 + byte()
        require(length >= 2) { message }
        val keep = code != 0xe1 && code != 0xed && code != 0xfe
        val data = if (keep) ByteArray(length) else null
        if (data != null) {
            data[0] = (length shr 8).toByte()
            data[1] = length.toByte()
        }
        for (i in 2 until length) {
            val value = byte()
            if (data != null) data[i] = value.toByte()
        }
        if (data != null) {
            when (code) {
                in 0xe0..0xef -> Unit
                0xdb -> { require(length >= 67) { message }; quantized = true }
                0xc4 -> { require(length >= 20) { message }; huffman = true }
                0xdd -> require(length == 4) { message }
                in 0xc0..0xc2 -> {
                    require(!frame && length >= 11 && length == 8 + 3 * (data[7].toInt() and 255) &&
                        (data[3].toInt() or data[4].toInt()) != 0 && (data[5].toInt() or data[6].toInt()) != 0) { message }
                    frame = true
                }
                0xda -> require(frame && quantized && huffman && length >= 8 &&
                    length == 6 + 2 * (data[2].toInt() and 255)) { message }
                else -> throw IllegalArgumentException(message)
            }
            marker(code)
            write(data)
        }
        scan = code == 0xda
        if (scan) entropy = false
    }
}
