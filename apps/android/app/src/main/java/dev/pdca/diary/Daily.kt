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

fun localFiles(app: DiaryApp) = app.noBackupFilesDir.listFiles().orEmpty()
    .filter { it.name.matches(Regex("""auto-\d{4}-\d\d-\d\d\.pdca""")) }.sortedByDescending { it.name }

fun localBackup(app: DiaryApp, force: Boolean = false) {
    val store = app.store
    if (!force && store.setting("auto") != "1") return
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
        check(temp.renameTo(File(app.noBackupFilesDir, "auto-${LocalDate.now()}.pdca")))
        localFiles(app).drop(7).forEach { it.delete() }
    } finally { temp.delete() }
}
