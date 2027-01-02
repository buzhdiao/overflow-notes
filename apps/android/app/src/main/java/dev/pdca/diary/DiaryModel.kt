package dev.pdca.diary

import android.app.Application
import android.net.Uri
import androidx.compose.runtime.*
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.MutableSharedFlow
import java.io.File
import java.time.LocalDate
import java.util.zip.ZipFile
import org.json.JSONObject

data class Snapshot(
    val raw: Map<LocalDate, Day> = emptyMap(),
    val days: Map<LocalDate, Day> = emptyMap(),
    val weather: Map<String, JSONObject> = emptyMap(),
    val settings: Map<String, String> = emptyMap(),
    val books: List<JSONObject> = emptyList(),
    val reviews: List<JSONObject> = emptyList(),
    val files: List<File> = emptyList()
)

enum class Page { Diary, Browse, Review, Books, Settings, Archive, History, Album, Private }
val pages = listOf(Page.Diary, Page.Browse, Page.Review, Page.Books)

internal class EntranceState {
    var locked by mutableStateOf(true)
        private set
    var destination by mutableStateOf<Page?>(null)
        private set
    var session by mutableIntStateOf(0)
        private set

    fun choose(target: Page) {
        if (locked && destination == null && target in pages) destination = target
    }

    fun authenticated(token: Int): Page? {
        if (!locked || token != session) return null
        val target = destination ?: return null
        destination = null
        locked = false
        return target
    }

    fun lock(resume: Page? = null) {
        session++
        locked = true
        destination = resume?.takeIf { it == Page.Archive || it in pages }
    }
}

class DiaryModel(application: Application) : AndroidViewModel(application) {
    val app = application as DiaryApp
    var inputCard = ""
    var inputSection = -1
    var preview by mutableStateOf<ImportPreview?>(null)
    var request: Transfer? = null
    var pending by mutableStateOf<(() -> Unit)?>(null)
    var inputDay: LocalDate = LocalDate.now()
    var data by mutableStateOf(Snapshot())
    var page by mutableStateOf(Page.Diary)
    var date by mutableStateOf(LocalDate.now())
    var entry by mutableStateOf(Day(date))
    var status by mutableStateOf("正在打开加密库…")
    var ready by mutableStateOf(false)
    var failed by mutableStateOf(false)
    private val entrance = EntranceState()
    val locked get() = entrance.locked
    val destination get() = entrance.destination
    val session get() = entrance.session
    var foreground by mutableStateOf(true)
    var appLock by mutableStateOf<JSONObject?>(null)
    val messages = MutableSharedFlow<String>(extraBufferCapacity = 16)
    private var revision = 0
    private var saved = 0
    private var snapshotAt = 0L
    var backupStatus by mutableStateOf("")
    private var backupJob: Job? = null
    var busy by mutableStateOf(false)
    val dirty get() = saved != revision || failed

    init { start() }

    fun say(text: String) { messages.tryEmit(text) }
    fun start() {
        viewModelScope.launch {
            try {
                val proof = withContext(app.disk) {
                    app.store.initialize()
                    runCatching { app.store.drafts.retry() }.onFailure { say("密文草稿待恢复，请检查存储空间") }
                    app.store.get("lock", "app")
                }
                appLock = proof
                reload()
                ready = true
            } catch (_: Exception) { status = "无法打开本地加密库，请检查存储空间后重试" }
        }
    }

    suspend fun reload() {
        val version = revision
        val result = withContext(app.disk) {
            with(app.store) {
                val raw = allDays()
                Snapshot(raw.associateBy { it.date }, resolveDays(raw),
                    rows("weather").associateBy { it.getString("day") },
                    (listOf("cardLibrary","appIdle","extended","font","dark","spacing","bold","auto","weather","remind","hints","idle","theme","paper") +
                        listOf("week","month","quarter","year").map { "reviewLayout-$it" } +
                        sections.indices.map { "hint$it" }).associateWith { setting(it) },
                    rows("book"), rows("review"), localFiles(app))
            }
        }
        data = result
        if (version == revision && saved == revision) {
            entry = result.days[date] ?: Day(date)
            status = "已保存"
        }
    }

    fun go(target: Page, day: LocalDate = date) {
        if (locked || busy || day > LocalDate.now()) return
        if (dirty) { say("正在保存，请稍后重试"); return }
        busy = true
        val token = session
        viewModelScope.launch {
            try {
                if (target == Page.Diary) withContext(app.disk) {
                    if (app.store.get("day", day.toString()) == null) app.store.put("day", day.toString(), Day(day).obj())
                }
                reload()
                if (token != session) return@launch
                date = day
                entry = data.days[day] ?: Day(day)
                page = target
                snapshotAt = 0
            } catch (_: Exception) { say("打开失败，请稍后重试") }
            finally { busy = false }
        }
    }

    fun change(value: Day, checkpoint: Boolean = false) {
        if (busy || locked || date != value.date) return
        touch()
        entry = runCatching {
            bindCards(entry, value.copy(removed = false), data.settings["cardLibrary"].orEmpty(),
                data.days[date.minusDays(1)]).also { it.checkPhotos() }
        }.getOrElse { say("卡片格式不正确或内容过长"); return }
        val version = ++revision
        val old = data.raw[date]
        val raw = if (entry.manual) entry else entry.copy(
            fields = entry.fields.changed(0, old?.fields?.get(0).orEmpty()),
            incoming = old?.incoming.orEmpty(), inherited = old?.inherited)
        val now = System.currentTimeMillis()
        val snap = checkpoint || now - snapshotAt >= 300000
        if (snap) snapshotAt = now
        status = "保存中"
        app.scope.launch {
            val success = runCatching { app.store.save(raw, snap) }.isSuccess
            withContext(Dispatchers.Main) {
                if (version == revision) {
                    failed = !success
                    if (success) {
                        saved = version
                        status = "已保存"
                        queueBackup()
                    } else {
                        snapshotAt = 0
                        status = "保存失败，点此重试"
                    }
                }
            }
        }
    }

    fun queueBackup() {
        backupJob?.cancel()
        if (data.settings["auto"] != "1") { backupStatus = ""; return }
        backupStatus = "已排队，等待写入备份"
        backupJob = app.scope.launch {
            for (attempt in 1..2) {
                delay(15000)
                if (runCatching { localBackup(app) }.isSuccess) {
                    val files = localFiles(app)
                    withContext(Dispatchers.Main) {
                        data = data.copy(files = files)
                        backupStatus = ""
                    }
                    break
                }
                withContext(Dispatchers.Main) {
                    backupStatus = if (attempt == 1) "备份失败，15 秒后重试" else "自动备份失败，请检查存储空间"
                    say(backupStatus)
                }
            }
        }
    }

    fun runJob(done: () -> Unit = {}, work: Store.() -> Unit) {
        if (busy || dirty) { say("请等待当前操作完成"); return }
        busy = true
        val token = session
        viewModelScope.launch {
            try {
                withContext(app.disk) { app.store.drafts.retry(); app.store.work() }
                reload()
                busy = false
                if (session == token) done()
                queueBackup()
            } catch (p: ImportPreview) {
                if (token == session && foreground) preview = p
            } catch (e: Exception) {
                say(if (e is IllegalArgumentException || e is IllegalStateException) e.message?.take(80) ?: "操作失败"
                    else "操作失败，请检查文件、密码及存储空间")
            } finally { busy = false }
        }
    }

    fun set(name: String, value: String) = runJob { set(name, value) }
    fun choose(target: Page) {
        if (foreground) entrance.choose(target)
    }

    fun enter(token: Int) {
        if (!foreground || appLock == null) return
        page = entrance.authenticated(token) ?: return
        morning()
    }

    private var touched = android.os.SystemClock.elapsedRealtime()
    fun touch() { touched = android.os.SystemClock.elapsedRealtime() }
    fun idleRemaining(minutes: Long) = touched + minutes * 60_000 - android.os.SystemClock.elapsedRealtime()

    fun home() {
        pending = null
        request = null
        inputCard = ""
        inputSection = -1
        lock(null)
    }

    private fun lock(resume: Page?) {
        preview = null
        entrance.lock(resume)
        if (page == Page.Private) page = Page.Diary
    }

    fun hide() {
        foreground = false
        // Keep the system picker destination behind the same password prompt.
        lock(if (request != null || inputCard.isNotEmpty() || inputSection >= 0 || pending != null) page else null)
    }
    fun morning() {
        if (locked || !ready) return
        viewModelScope.launch {
            runCatching {
                withContext(app.disk) { app.store.initialize(); app.store.drafts.retry() }
                if (data.settings["weather"] == "1" && java.time.LocalTime.now().hour >= 1)
                    captureWeather(app)
            }
            if (!dirty && !busy) runCatching { reload() }
        }
    }

    fun weatherNow() = viewModelScope.launch {
        runCatching { captureWeather(app); reload() }.onFailure { say("天气暂不可用，可手动填写") }
    }

    fun importPhoto(uri: Uri, section: Int, target: LocalDate, owner: String = "") {
        if (target != date || section !in sections.indices) return
        val name = "${section}_${id()}"
        runJob {
            transaction {
                app.contentResolver.openInputStream(uri)!!.buffered().use { stream ->
                    val bytes = ByteArray(CHUNK)
                    var part = 0
                    while (true) {
                        val n = stream.readNBytesCompat(bytes)
                        if (n == 0) break
                        require(part < 2730)
                        write(name, part++, bytes.copyOf(n))
                    }
                    require(part > 0)
                }
                val row = raw(target)
                val bound = bindCards(row, row.copy(removed = false), setting("cardLibrary"), raw(target.minusDays(1)))
                val edited = bound.copy(photos = row.photos + name)
                save(if (owner.isEmpty()) edited else edited.withOwners(
                    bound.layout.attachments + (row.photos.size to owner)), true)
            }
        }
    }

    fun transfer(uri: Uri?, local: File?, action: String, password: String, prefix: String,
                 skip: Boolean, fill: MergeOptions, confirmed: String? = null, options: ZipOptions = ZipOptions()): Unit = runJob {
        val resolver = app.contentResolver
        if (action == "zip" || action == "backup") {
            val lib = library(prefix, action == "backup")
            resolver.openFileDescriptor(requireNotNull(uri), "rw")!!.use { fd ->
                require(fd.statSize == 0L) { "请选择新的空文件" }
                val file = java.io.FileOutputStream(fd.fileDescriptor)
                try {
                    if (action == "zip") exportZip(lib, this, file, options) else backup(lib, this, file, password)
                    file.fd.sync()
                } catch (e: Exception) {
                    runCatching { file.channel.truncate(0) }
                    throw e
                }
            }
            say("导出完成，共 ${lib.days.size} 天")
        } else {
            if (confirmed != null) {
                runCatching { safetyBackup(app, local) }.getOrElse {
                    error("恢复前快照创建失败，请检查存储空间，尚未导入")
                }
            }
            val report = transaction {
                val lib = when {
                    local != null -> local.inputStream().use { readBackup(it, this, setting("autoKey")) }
                    action == "fromZip" -> resolver.openFileDescriptor(requireNotNull(uri), "r")!!.use {
                        ZipFile("/proc/self/fd/${it.fd}").use { zip -> readZip(zip, this) }
                    }
                    else -> resolver.openInputStream(requireNotNull(uri))!!.use { readBackup(it, this, password) }
                }
                val identity = lib.previewId(this)
                val result = merge(lib, skip, fill)
                if (confirmed == null) throw ImportPreview(result) {
                    transfer(uri, local, action, password, prefix, skip, fill, identity + result)
                }
                require(identity + result == confirmed) { "内容已变化，请重新预览" }
                result
            }
            say(report)
        }
    }
}
