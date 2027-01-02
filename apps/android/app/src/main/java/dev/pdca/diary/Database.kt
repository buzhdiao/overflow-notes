package dev.pdca.diary

import android.annotation.SuppressLint
import android.content.Context
import android.content.SharedPreferences
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import androidx.room.*
import net.zetetic.database.sqlcipher.SupportOpenHelperFactory
import org.json.JSONObject
import java.security.KeyStore
import java.time.LocalDate
import java.util.concurrent.Callable
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

@Entity(primaryKeys = ["kind", "uid"])
data class Record(val kind: String, val uid: String, val body: String) {
    fun obj() = JSONObject(body)
}
@Entity(primaryKeys = ["name", "part"])
data class Picture(val name: String, val part: Int, val bytes: ByteArray)

@Dao
interface DiaryDao {
    @Query("SELECT * FROM Record WHERE kind=:kind ORDER BY uid")
    fun all(kind: String): List<Record>
    @Query("SELECT * FROM Record WHERE kind=:kind AND uid=:uid")
    fun get(kind: String, uid: String): Record?
    @Insert(onConflict = OnConflictStrategy.REPLACE)
    fun put(row: Record)
    @Query("DELETE FROM Record WHERE kind=:kind AND uid=:uid")
    fun remove(kind: String, uid: String)
    @Insert fun add(pic: Picture)
    @Query("SELECT bytes FROM Picture WHERE name=:name AND part=:part")
    fun block(name: String, part: Int): ByteArray?
    @Query("SELECT COUNT(*) FROM Picture WHERE name=:name") fun parts(name: String): Int
    @Query("SELECT DISTINCT name FROM Picture") fun names(): List<String>
    @Query("DELETE FROM Picture WHERE name=:name") fun discard(name: String)
}

interface DiaryStorage {
    fun dao(): DiaryDao
    fun <T> atomic(action: () -> T): T
    fun checkIntegrity(): Boolean
}

@Database(entities = [Record::class, Picture::class], version = 1)
abstract class DiaryDb : RoomDatabase(), DiaryStorage {
    abstract override fun dao(): DiaryDao
    override fun <T> atomic(action: () -> T): T = runInTransaction(Callable { action() })
    override fun checkIntegrity() = openHelper.readableDatabase.query("PRAGMA quick_check").use {
        it.moveToFirst() && it.getString(0) == "ok"
    }
}

private const val DB_NAME = "pdca.db"
private const val ALIAS = "pdca.storage.v1"
fun deviceKey(alias: String, authenticated: Boolean = false): SecretKey {
    val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
    (ks.getKey(alias, null) as? SecretKey)?.let { return it }
    val spec = KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
        .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
        .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
        .setUserAuthenticationRequired(authenticated)
    return KeyGenerator.getInstance("AES", "AndroidKeyStore").run { init(spec.build()); generateKey() }
}

// KTX edit(commit = true) returns Unit. A failed commit must stop database creation.
@SuppressLint("UseKtx")
internal fun saveWrappedKey(prefs: SharedPreferences, encoded: String) {
    check(prefs.edit().putString("db", encoded).commit()) { "数据库密钥保存失败" }
}

fun openDb(context: Context): DiaryDb {
    System.loadLibrary("sqlcipher")
    val prefs = context.getSharedPreferences("wrapped", Context.MODE_PRIVATE)
    val wrapped = prefs.getString("db", null)
    val cipher = Cipher.getInstance("AES/GCM/NoPadding")
    val pass = if (wrapped == null) {
        check(!context.getDatabasePath(DB_NAME).exists())
        cipher.init(Cipher.ENCRYPT_MODE, deviceKey(ALIAS))
        Secrets.random().also {
            saveWrappedKey(prefs, Secrets.encode(cipher.iv + cipher.doFinal(it)))
        }
    } else {
        val data = Secrets.decode(wrapped)
        cipher.init(Cipher.DECRYPT_MODE, deviceKey(ALIAS), GCMParameterSpec(128, data, 0, 12))
        cipher.doFinal(data, 12, data.size - 12)
    }
    return Room.databaseBuilder(context, DiaryDb::class.java, DB_NAME)
        .openHelperFactory(SupportOpenHelperFactory(pass))
        .build()
}

class Store(private val db: DiaryStorage) : Media {
    private val dao = db.dao()
    val drafts = Drafts(this)
    override fun read(name: String, part: Int) = dao.block(name, part)
    override fun write(name: String, part: Int, data: ByteArray) = dao.add(Picture(name, part, data))
    fun <T> transaction(action: () -> T): T = db.atomic(action)
    fun rows(kind: String) = dao.all(kind).map { it.obj() }
    fun get(kind: String, uid: String) = dao.get(kind, uid)?.obj()
    fun put(kind: String, uid: String, value: JSONObject) {
        val body = value.toString()
        require(body.toByteArray().size <= 1500 * 1024) { "单条内容过长，请拆分后保存" }
        dao.put(Record(kind, uid, body))
    }
    fun delete(kind: String, uid: String) = dao.remove(kind, uid)
    fun setting(name: String) = get("settings", name)?.optString("v").orEmpty()
    fun set(name: String, value: String) = put("settings", name, json("v" to value))
    fun initialize() = transaction {
        if (get("book", "default") == null) put("book", "default",
            json("name" to "默认笔记本", "id" to "default", "salt" to "", "proof" to ""))
        val today = LocalDate.now()
        var date = setting("last").takeIf { it.isNotEmpty() }?.let(LocalDate::parse) ?: today
        if (date > today) date = today
        while (date <= today) {
            if (get("day", date.toString()) == null) put("day", date.toString(), Day(date).obj())
            date = date.plusDays(1)
        }
        set("last", today.toString())
        val cutoff = System.currentTimeMillis() - 30L * 86400000
        for (kind in listOf("history", "noteHistory", "privateHistory")) {
            dao.all(kind).filter { it.obj().getLong("time") < cutoff }.forEach { delete(kind, it.uid) }
        }
        rows("note").filter { it.optLong("deleted", Long.MAX_VALUE) < cutoff }.forEach { delete("note", it.getString("id")) }
        if (setting("cleaned") != today.toString()) { cleanMedia(); set("cleaned", today.toString()) }
    }

    fun allDays() = rows("day").map(Day::parse)
    fun days() = resolveDays(allDays())
    fun raw(date: LocalDate) = get("day", date.toString())?.let(Day::parse) ?: Day(date)
    fun remember(kind: String, uid: String, value: JSONObject, trash: Boolean = false) {
        if (kind == "privateHistory" || kind == "noteHistory") {
            rows(kind).filter { it.getString("owner") == uid }.sortedByDescending { it.getLong("time") }
                .drop(19).forEach { delete(kind, it.getString("id")) }
        }
        val key = id()
        put(kind, key, json("id" to key, "owner" to uid, "time" to System.currentTimeMillis(),
            "trash" to trash, "value" to value))
    }
    fun save(day: Day, snapshot: Boolean = false) = transaction {
        day.checkPhotos()
        val old = raw(day.date)
        val key = day.date.toString()
        if (snapshot && !old.removed && (old.cards.isNotEmpty() || old.recorded() || old.manual || old.fields[0].isNotEmpty() || day.removed))
            remember("history", key, old.obj(), day.removed)
        put("day", key, day.obj())
        if (day.fields[3].isNotEmpty() || day.removed) {
            val next = raw(day.date.plusDays(1))
            if (!next.manual && !next.removed && (next.fields[0].isNotEmpty() || next.inherited != null)) {
                put("day", next.date.toString(), next.copy(fields = next.fields.changed(0, mergeTasks("", next.incoming)),
                    inherited = null).obj())
            }
        }
    }

    fun library(prefix: String = "", full: Boolean = true): Library {
        drafts.retry()
        val lib = Library()
        lib.days.addAll(days().values.filter { !it.removed && it.date <= LocalDate.now() && it.date.toString().startsWith(prefix) })
        rows("weather").forEach { lib.weather[it.getString("day")] = it }
        if (full) {
            lib.books.addAll(rows("book"))
            lib.notes.addAll(rows("note").filterNot { it.has("deleted") })
            lib.privateRows.addAll(rows("private"))
            lib.reviews.addAll(rows("review"))
        }
        return lib
    }

    fun merge(lib: Library, skipLocked: Boolean, options: MergeOptions): String {
        var photos = 0
        var ignored = 0
        var notes = 0
        var reviews = 0
        var added = 0
        var kept = 0
        var filled = 0
        var skipped = 0
        val blocked = mutableSetOf<String>()
        fun conflicts(local: JSONObject?, incoming: JSONObject, field: String): Boolean {
            val mismatch = local != null && (local.getString("salt") != incoming.getString("salt") ||
                local.getString(field) != incoming.getString(field))
            require(!mismatch || skipLocked) { "加密区凭据冲突，已取消导入。可选择跳过冲突区" }
            if (mismatch) skipped++
            return mismatch
        }
        require(options.diaries || options.privateDiary || options.notebooks || options.reviews) { "请选择恢复内容" }
        require(options.startDay == null || options.endDay == null || options.startDay <= options.endDay) {
            "结束日期不能早于开始日期"
        }
        val privateEntries = if (!options.privateDiary) emptyList() else lib.privateRows.drop(1).filter {
            options.includes(LocalDate.parse(it.getString("stamp")))
        }
        val key = lib.privateRows.firstOrNull()
        val restoreKey = options.privateDiary &&
            (privateEntries.isNotEmpty() || options.startDay == null && options.endDay == null)
        if (key != null && restoreKey && !conflicts(get("private","key"), key, "encrypted")) {
            for (row in listOf(key) + privateEntries) {
                val stamp = row.getString("stamp")
                if (get("private", stamp) == null && get("privateDeleted", stamp) == null) put("private", stamp, row)
            }
        }
        for (book in lib.books) {
            val uid = book.getString("id")
            if (!options.notebooks || options.bookName.isNotBlank() && options.bookName.trim() != book.getString("name")) {
                blocked.add(uid)
                continue
            }
            val local = get("book", uid)
            if (conflicts(local, book, "proof")) blocked.add(uid)
            else if (local == null) put("book", uid, book)
        }
        for (note in lib.notes) {
            val uid = note.getString("id")
            if (note.getString("book") !in blocked && get("note", uid) == null) { put("note", uid, note); notes++ }
        }
        if (options.reviews) for (r in lib.reviews) {
            val uid = r.getString("kind") + ":" + r.getString("start")
            if (get("review", uid) == null) { put("review", uid, r); reviews++ }
        }
        val incomingDates = lib.days.filter { options.diaries && options.includes(it.date) }.map { it.date }.toSet()
        for (d in lib.days) {
            if (d.date !in incomingDates) {
                d.photos.forEach { dao.discard(it) }
                continue
            }
            val date = d.date.toString()
            val local = raw(d.date)
            val prev = raw(d.date.minusDays(1))
            val base = if (prev.removed || prev.date in incomingDates || prev.fields[3].isNotEmpty()) ""
                else d.inherited ?: d.fields[0]
            val linked = d.incoming.filter { raw(it.source).let { day -> !day.removed && !day.manual } }
            val incoming = if (d.manual) d else d.copy(fields = d.fields.changed(0, mergeTasks(base, linked)),
                incoming = linked, inherited = if (linked.isEmpty()) null else base)
            val keep = if (local.removed) !options.removed else
                local.cards.isNotEmpty() || local.recorded() || local.manual || local.fields[0].isNotEmpty()
            if (keep) {
                val merged = fillDay(local, incoming, prev, options)
                for (name in d.photos) if (name !in merged.photos) { dao.discard(name); ignored++ } else photos++
                if (merged != local) { save(merged, true); filled++ } else kept++
            } else {
                save(incoming.copy(weather = local.weather.ifEmpty { d.weather }))
                photos += d.photos.size
                added++
            }
            if ((!local.removed || options.removed) && get("weather", date) == null)
                lib.weather[date]?.let { put("weather", date, it) }
        }
        return "新增 $added 天，保留 $kept 天，补齐 $filled 天，跳过 $skipped 个冲突区。新增 $notes 篇笔记、$reviews 篇复盘、$photos 张图片，跳过 $ignored 张图片，源文件缺失 ${lib.missing} 张原图。"
    }

    fun movePicture(date: LocalDate, name: String, section: Int) = transaction {
        val day = raw(date)
        require(name in day.photos && section in sections.indices)
        val target = "${section}_${id()}"
        val count = dao.parts(name)
        require(count > 0)
        for (part in 0 until count) write(target, part, requireNotNull(read(name, part)))
        val index = day.photos.indexOf(name)
        val moved = day.withOwners(day.layout.attachments - index)
        save(moved.copy(photos = day.photos.changed(index, target)).revealField(section), true)
    }

    fun checkStorage(): String {
        check(db.checkIntegrity()) { "数据库检查异常，请先备份" }
        val names = dao.names().toSet()
        val used = references()
        var broken = (used - names).size
        for (name in names) {
            var count = 0
            var size = CHUNK
            while (size == CHUNK) {
                val block = read(name, count) ?: break
                size = block.size
                count++
            }
            if (count != dao.parts(name) || size !in 1..CHUNK) broken++
        }
        return "数据库快速检查通过。共 ${names.size} 张图片，$broken 张缺失或分块异常，${(names - used).size} 张未引用。"
    }

    private fun references(): Set<String> {
        val used = allDays().flatMap { it.photos }.toMutableSet()
        rows("history").forEach { used.addAll(it.getJSONObject("value").list("photos")) }
        return used
    }

    fun cleanMedia() = transaction {
        val used = references()
        dao.names().filterNot(used::contains).forEach(dao::discard)
    }
}
