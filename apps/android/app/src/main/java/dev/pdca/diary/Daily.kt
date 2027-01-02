package dev.pdca.diary

import android.Manifest
import android.app.*
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.location.LocationManager
import android.os.Build
import androidx.core.content.ContextCompat
import androidx.core.location.LocationManagerCompat
import android.os.CancellationSignal
import androidx.work.*
import kotlinx.coroutines.*
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.time.*
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import kotlin.math.round
import org.json.JSONObject

class DiaryApp : Application() {
    val disk = Executors.newSingleThreadExecutor().asCoroutineDispatcher()
    val scope = CoroutineScope(SupervisorJob() + disk)
    val store by lazy { Store(openDb(this)) }
    override fun onCreate() {
        super.onCreate()
        schedule(this)
    }
}

fun schedule(context: Context) {
    val now = ZonedDateTime.now()
    val next = now.toLocalDate().atTime(1, 0).atZone(now.zone).let { if (it > now) it else it.plusDays(1) }
    val work = OneTimeWorkRequestBuilder<DailyWorker>()
        .setInitialDelay(Duration.between(now, next).toMillis(), TimeUnit.MILLISECONDS).build()
    WorkManager.getInstance(context).enqueueUniqueWork("day-${next.toLocalDate()}", ExistingWorkPolicy.KEEP, work)
}

fun permitted(c: Context, permission: String) =
    ContextCompat.checkSelfPermission(c, permission) == PackageManager.PERMISSION_GRANTED

class DailyWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result {
        val app = applicationContext as DiaryApp
        schedule(app)
        return try {
            val weather = withContext(app.disk) {
                val db = app.store
                db.initialize()
                if (db.setting("remind") == "1") notifyDiary(app)
                db.setting("weather") == "1"
            }
            if (weather && (Build.VERSION.SDK_INT < 29 || permitted(app, Manifest.permission.ACCESS_BACKGROUND_LOCATION)))
                runCatching { captureWeather(app) }
            withContext(app.disk) { localBackup(app) }
            Result.success()
        } catch (_: Exception) { if (runAttemptCount < 3) Result.retry() else Result.failure() }
    }
}

private fun notifyDiary(c: Context) {
    if (Build.VERSION.SDK_INT >= 33 && !permitted(c, Manifest.permission.POST_NOTIFICATIONS)) return
    val manager = c.getSystemService(NotificationManager::class.java)
    manager.createNotificationChannel(NotificationChannel("diary", "日记提醒", NotificationManager.IMPORTANCE_LOW))
    val intent = PendingIntent.getActivity(c, 0, Intent(c, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
    manager.notify(1, Notification.Builder(c, "diary").setContentTitle("PDCA 日记")
        .setContentText("今天的日记已准备好").setSmallIcon(R.drawable.diary)
        .setContentIntent(intent).setAutoCancel(true).build())
}

fun observation(day: LocalDate, place: String, summary: String, temp: Double?, time: LocalTime): JSONObject {
    val date = day.atTime(time).atZone(ZoneId.systemDefault())
    require(date.toLocalTime() == time)
    val stamp = date.toInstant().toEpochMilli()
    return json("day" to day.toString(), "captured" to stamp, "observed" to stamp,
        "offsetMinutes" to date.offset.totalSeconds / 60, "place" to place, "summary" to summary,
        "latitude" to 0, "longitude" to 0, "temperature" to temp, "status" to "manual", "source" to "手动")
}

@Suppress("DEPRECATION")
suspend fun captureWeather(app: DiaryApp) {
    val date = LocalDate.now()
    val stamp = date.toString()
    val existing = withContext(app.disk) {
        check(app.store.setting("weather") == "1")
        app.store.get("weather", stamp)
    }
    if (existing != null && existing.optString("summary").isNotBlank()) return
    val item = existing ?: run {
        require(permitted(app, Manifest.permission.ACCESS_COARSE_LOCATION)) { "需要大致位置权限" }
        val manager = app.getSystemService(LocationManager::class.java)
        val fix = withTimeoutOrNull(25000) {
            suspendCancellableCoroutine<android.location.Location?> { continuation ->
                val signal = CancellationSignal()
                continuation.invokeOnCancellation { signal.cancel() }
                try {
                    LocationManagerCompat.getCurrentLocation(manager, LocationManager.NETWORK_PROVIDER, signal,
                        ContextCompat.getMainExecutor(app)) { continuation.resumeWith(kotlin.Result.success(it)) }
                } catch (_: SecurityException) {
                    continuation.resumeWith(kotlin.Result.success(null))
                }
            }
        } ?: error("定位暂不可用，请手动选择天气")
        val lat = round(fix.latitude * 100) / 100
        val lon = round(fix.longitude * 100) / 100
        observation(date, "$lat°, $lon°", "", null, LocalTime.now()).put("source", "Open-Meteo")
            .put("latitude", lat).put("longitude", lon).put("status", "pending").also { pending ->
                withContext(app.disk) {
                    if (app.store.get("weather", stamp) == null && app.store.setting("weather") == "1")
                        app.store.put("weather", stamp, pending)
                }
            }
    }
    require(date == LocalDate.now() && withContext(app.disk) { app.store.setting("weather") == "1" })
    val current = withContext(Dispatchers.IO) {
        val url = "https://api.open-meteo.com/v1/forecast?latitude=${item.getDouble("latitude")}" +
            "&longitude=${item.getDouble("longitude")}&current=temperature_2m,weather_code"
        val conn = URL(url).openConnection() as HttpURLConnection
        try {
            conn.connectTimeout = 12000
            conn.readTimeout = 12000
            JSONObject(conn.inputStream.bufferedReader().use { it.readText() }).getJSONObject("current")
        } finally { conn.disconnect() }
    }
    val summary = when (current.getInt("weather_code")) {
        0, 1 -> "晴"
        2 -> "多云"
        3 -> "阴"
        45, 48 -> "雾"
        in 51..67, in 80..82 -> "雨"
        in 71..77, 85, 86 -> "雪"
        in 95..99 -> "雷雨"
        else -> "其他"
    }
    withContext(app.disk) {
        val local = app.store.get("weather", stamp)
        if (date == LocalDate.now() && app.store.setting("weather") == "1" &&
            local?.optLong("captured") == item.getLong("captured") && local.optString("source") != "手动") {
            app.store.put("weather", stamp, item.put("status", "success").put("summary", summary)
                .put("temperature", current.getDouble("temperature_2m")).put("observed", System.currentTimeMillis()))
        }
    }
}

private val regularCopy = Regex("""(?:auto|weekly|monthly)-[0-9]{4}-[0-9]{2}-[0-9]{2}[.]pdca""")
private val safetyCopy = Regex("""before-restore-[0-9]+[.]pdca""")

fun localFiles(app: DiaryApp) = app.noBackupFilesDir.listFiles().orEmpty()
    .filter { regularCopy.matches(it.name) || safetyCopy.matches(it.name) }.sortedByDescending { it.lastModified() }

fun backupLabel(file: File): String {
    val kind = when {
        file.name.startsWith("weekly-") -> "每周"
        file.name.startsWith("monthly-") -> "每月"
        file.name.startsWith("before-restore-") -> "恢复前"
        else -> "每日"
    }
    val stamp = java.text.DateFormat.getDateTimeInstance(java.text.DateFormat.SHORT, java.text.DateFormat.SHORT)
    return "$kind · ${stamp.format(java.util.Date(file.lastModified()))} · ${maxOf(1L,file.length()/1024)} KB"
}

fun localBackup(app: DiaryApp, force: Boolean = false) {
    if (!force && app.store.setting("auto") != "1") return
    val today = LocalDate.now()
    val daily = File(app.noBackupFilesDir, "auto-$today.pdca")
    writeLocalCopy(app, daily)
    localFiles(app).filter { it.name.startsWith("auto-") }.sortedByDescending { it.name }
        .drop(7).filterNot { it == daily }.forEach { it.delete() }
    if (app.store.setting("extended") == "1") {
        retainPeriod(daily, today, "weekly", 4)
        retainPeriod(daily, today, "monthly", 12)
    }
}

// Retain a verified, encrypted snapshot. Rotate only after the new file is durable.
internal fun retainPeriod(daily: File, today: LocalDate, kind: String, limit: Int) {
    val dir = requireNotNull(daily.parentFile)
    val target = File(dir, "$kind-$today.pdca")
    val temp = File.createTempFile(kind, ".tmp", dir)
    try {
        daily.inputStream().use { input ->
            temp.outputStream().use { output -> input.copyTo(output); output.fd.sync() }
        }
        check(temp.length() == daily.length() && temp.renameTo(target))
    } finally { temp.delete() }
    val dates = dir.listFiles().orEmpty().filter { it.name.startsWith("$kind-") && regularCopy.matches(it.name) }
        .sortedByDescending { it.name }
    val seen = mutableSetOf<LocalDate>()
    for (file in dates) {
        val day = LocalDate.parse(file.nameWithoutExtension.substringAfter('-'))
        val start = if (kind == "weekly") day.with(DayOfWeek.MONDAY) else day.withDayOfMonth(1)
        if ((!seen.add(start) || seen.size > limit) && file != target) file.delete()
    }
}

fun safetyBackup(app: DiaryApp, source: File?) {
    val file = File(app.noBackupFilesDir, "before-restore-${System.currentTimeMillis()}.pdca")
    check(!file.exists())
    writeLocalCopy(app, file)
    val copies = localFiles(app).filter { safetyCopy.matches(it.name) }
    val previous = source?.takeIf { it in copies } ?: copies.firstOrNull { it != file }
    copies.filterNot { it == file || it == previous }.forEach { it.delete() }
}

private fun writeLocalCopy(app: DiaryApp, target: File) {
    val store = app.store
    val password = store.setting("autoKey").ifEmpty {
        Secrets.encode(Secrets.random()).also { store.set("autoKey", it) }
    }
    val temp = File.createTempFile("auto", ".tmp", app.noBackupFilesDir)
    try {
        temp.outputStream().use { backup(store.library(), store, it, password); it.fd.sync() }
        temp.inputStream().use { readBackup(it, object : Media {
            override fun read(name: String, part: Int): ByteArray? = null
            override fun write(name: String, part: Int, data: ByteArray) {}
        }, password) }
        check(temp.renameTo(target))
    } finally { temp.delete() }
}
