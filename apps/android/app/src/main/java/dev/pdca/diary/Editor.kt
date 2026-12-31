package dev.pdca.diary

import android.app.Activity
import android.app.DatePickerDialog
import android.content.Intent
import android.speech.RecognizerIntent
import android.text.format.DateFormat
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts.*
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.*
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.*
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import androidx.exifinterface.media.ExifInterface
import androidx.compose.ui.graphics.asImageBitmap
import kotlinx.coroutines.*
import java.io.InputStream
import java.time.*
import java.time.format.DateTimeFormatter
import java.util.Locale

fun pickDate(ctx: android.content.Context, date: LocalDate, future: Boolean = false, choose: (LocalDate) -> Unit) {
    DatePickerDialog(ctx, { _, year, month, day -> choose(LocalDate.of(year, month + 1, day)) },
        date.year, date.monthValue - 1, date.dayOfMonth).apply {
        if (!future) datePicker.maxDate = System.currentTimeMillis()
        else datePicker.minDate = date.plusDays(1).atStartOfDay(ZoneId.systemDefault()).toInstant().toEpochMilli()
    }.show()
}

@Composable fun WeatherDialog(vm: DiaryModel, close: () -> Unit) {
    val old = vm.data.weather[vm.date.toString()]
    var city by remember { mutableStateOf(old?.optString("place").orEmpty()) }
    var type by remember { mutableStateOf(old?.optString("summary").orEmpty()) }
    var temp by remember { mutableStateOf(old?.optString("temperature")?.takeUnless { it == "null" }.orEmpty()) }
    var time by remember { mutableStateOf(old?.let {
        Instant.ofEpochMilli(it.getLong("captured")).atOffset(ZoneOffset.ofTotalSeconds(it.optInt("offsetMinutes") * 60))
            .format(DateTimeFormatter.ofPattern("HH:mm"))
    } ?: "01:00") }
    Ask("补写天气", close, {
        val number = temp.toDoubleOrNull()
        val clock = runCatching { LocalTime.parse(time) }.getOrNull()
        if (type.isBlank() || clock == null || (temp.isNotBlank() && (number == null || number !in -100.0..100.0))) {
            vm.say("请检查天气、时间和气温")
        } else {
            val date = vm.date
            vm.runJob(close) {
                val item = observation(date, city.trim(), type.trim(), number, clock)
                old?.let {
                    val offset = it.optInt("offsetMinutes")
                    val stamp = date.atTime(clock).toInstant(ZoneOffset.ofTotalSeconds(offset * 60)).toEpochMilli()
                    item.put("offsetMinutes", offset).put("captured", stamp).put("observed", stamp)
                }
                put("weather", date.toString(), item)
            }
        }
    }) {
        Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            listOf("晴","多云","阴","小雨","大雨","雪","雾","雷雨").forEach {
                FilterChip(type == it, { type = it }, { Text(it) })
            }
        }
        Input(type, "天气") { type = it }
        Input(city, "地点") { city = it }
        Input(temp, "气温 ℃") { temp = it }
        Input(time, "当地时间 HH:mm") { time = it }
    }
}

@Composable fun Editor(vm: DiaryModel) {
    val ctx = LocalContext.current
    val d = vm.entry
    var score by remember { mutableStateOf(false) }
    var meta by remember { mutableStateOf(false) }
    var weather by remember { mutableStateOf(false) }
    var taps by remember { mutableIntStateOf(0) }
    var last by remember { mutableLongStateOf(0L) }
    val actions = LocalActions.current
    if (weather) WeatherDialog(vm) { weather = false }
    if (score) {
        var value by remember { mutableFloatStateOf((d.score ?: 0).toFloat()) }
        Ask("每日分数", { score = false }, { vm.change(d.copy(score = value.toInt())); score = false }) {
            Heading("${value.toInt()} / 100")
            Slider(value, { value = it }, valueRange = 0f..100f, steps = 99)
            TextButton(onClick = { vm.change(d.copy(score = null)); score = false }) { Text("恢复未评分") }
        }
    }
    if (meta) {
        var mood by remember { mutableStateOf(d.mood) }
        var tags by remember { mutableStateOf(d.tags.joinToString("，")) }
        Ask("心情和标签", { meta = false }, {
            vm.change(d.copy(mood = mood.trim(), tags = tags.split(',', '，').map { it.trim() }.filter { it.isNotBlank() }.distinct()))
            meta = false
        }) {
            Input(mood, "今天感觉如何？") { mood = it }
            Input(tags, "用逗号分隔标签") { tags = it }
        }
    }
    Sheet {
        Row(verticalAlignment = Alignment.CenterVertically) {
            IconAction("前一天", Icons.AutoMirrored.Filled.ArrowBack) { vm.go(Page.Diary, vm.date.minusDays(1)) }
            Text(vm.date.format(DateTimeFormatter.ofPattern("yyyy 年 M 月 d 日  E", Locale.CHINA)),
                Modifier.weight(1f).clickable { pickDate(ctx, vm.date) { vm.go(Page.Diary, it) } },
                fontSize = 18.sp, fontWeight = FontWeight.Bold)
            if (vm.date < LocalDate.now()) {
                TextButton(onClick = { vm.go(Page.Diary, LocalDate.now()) }) { Text("今天") }
                IconAction("后一天", Icons.AutoMirrored.Filled.ArrowForward) { vm.go(Page.Diary, vm.date.plusDays(1)) }
            }
        }
        Surface(shape = RoundedCornerShape(22.dp), color = accent, contentColor = Color.White) {
            Column(Modifier.fillMaxWidth().padding(16.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.clickable {
                        val now = android.os.SystemClock.elapsedRealtime()
                        taps = if (now - last < 550) taps + 1 else 1
                        last = now
                        if (taps >= 3) { taps = 0; vm.go(Page.Private) }
                    }.padding(end = 18.dp)) {
                        Text("每日分数", fontSize = 13.sp)
                        Text((d.score ?: 0).toString(), fontSize = 38.sp, fontWeight = FontWeight.Bold)
                    }
                    FilledTonalButton(onClick = { score = true }) { Text(if (d.score == null) "评分" else "修改") }
                    Spacer(Modifier.weight(1f))
                    IconButton(onClick = { vm.change(d.copy(favorite = !d.favorite)) }) {
                        Icon(Icons.Default.Star, "收藏", tint = if (d.favorite) Color(0xffffd88c) else Color.White.copy(.44f))
                    }
                }
                val w = vm.data.weather[vm.date.toString()]
                val label = listOfNotNull(w?.optString("place"), w?.optString("summary"),
                    w?.takeUnless { it.isNull("temperature") }?.let { "${it.optDouble("temperature")}℃" },
                    w?.optString("source")).filter(String::isNotBlank).joinToString(" · ")
                Text(label.ifBlank { d.weather.ifBlank { "＋ 补写天气和地点" } },
                    Modifier.fillMaxWidth().clickable { weather = true }.padding(vertical = 8.dp))
                Text((listOf(d.mood) + d.tags.map { "#$it" }).joinToString("  ").ifBlank { "＋ 心情与标签" },
                    Modifier.fillMaxWidth().clickable { meta = true }.padding(vertical = 6.dp), fontSize = 14.sp)
            }
        }
        for (i in displayOrder) {
            CardBlock {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Heading(sections[i])
                    Spacer(Modifier.weight(1f))
                    if (i == 4) TextButton(onClick = {
                        val now = LocalTime.now().format(DateTimeFormatter.ofPattern("HH:mm"))
                        vm.change(d.edit(i, d.fields[i] + (if (d.fields[i].isBlank()) "" else "\n") + "$now  "))
                    }) { Text("时间") }
                    TextButton(onClick = {
                        vm.inputSection = i; vm.inputDay = vm.date
                        actions.photo(PickVisualMediaRequest(PickVisualMedia.ImageOnly))
                    }) { Text("图片") }
                    TextButton(onClick = {
                        vm.inputSection = i; vm.inputDay = vm.date
                        runCatching { actions.voice(Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                            .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                            .putExtra(RecognizerIntent.EXTRA_LANGUAGE, "zh-CN")) }
                            .onFailure { vm.say("请安装支持中文的系统语音服务") }
                    }) { Text("语音") }
                }
                if (i == 0 && !d.manual && d.fields[i].isNotEmpty()) Caption("自动继承 · 编辑后独立保存")
                Writing(vm, d.fields[i], if (vm.data.settings["hints"] == "0") "" else
                    listOf("今天要完成什么？","做了哪些事？","哪些地方值得改进？","留给明天的行动","写下今天的琐事与心情…")[i]) {
                    vm.change(d.edit(i, it))
                }
                if (i == 0) Tasks(d.fields[0], vm.date, { vm.change(d.edit(0, it)) }) { carry ->
                    val action = listOf(d.fields[3], carry).filter(String::isNotBlank).joinToString("\n")
                    vm.change(d.edit(3, action))
                }
                d.photos.filter { it.startsWith("${i}_") }.forEach { name ->
                    Photo(vm, name) { vm.change(vm.entry.copy(photos = vm.entry.photos - name), true) }
                }
            }
        }
        Caption("输入后自动保存  ·  ${d.fields.sumOf { it.count { c -> !c.isWhitespace() } }} 字")
    }
}

@Composable fun Writing(vm: DiaryModel, value: String, hint: String, change: (String) -> Unit) {
    val size = vm.data.settings["font"]?.toIntOrNull() ?: 17
    val line = vm.data.settings["spacing"]?.toFloatOrNull() ?: 1.55f
    TextField(value, change, Modifier.fillMaxWidth(), enabled = !vm.busy, minLines = 3,
        placeholder = { Text(hint) }, textStyle = LocalTextStyle.current.copy(fontSize = size.sp,
            lineHeight = (size * line).sp, fontWeight = if (vm.data.settings["bold"] == "1") FontWeight.Bold else FontWeight.Normal),
        colors = TextFieldDefaults.colors(unfocusedContainerColor = MaterialTheme.colorScheme.background,
            focusedContainerColor = MaterialTheme.colorScheme.background,
            focusedIndicatorColor = Color.Transparent, unfocusedIndicatorColor = Color.Transparent),
        shape = RoundedCornerShape(12.dp))
}

@Composable fun Tasks(plan: String, day: LocalDate, change: (String) -> Unit, carry: (String) -> Unit) {
    val ctx = LocalContext.current
    var input by remember { mutableStateOf("") }
    val lines = plan.lines()
    val pending = mutableListOf<String>()
    lines.forEachIndexed { i, line ->
        val task = Task.parse(line) ?: return@forEachIndexed
        if (task.state == " ") pending.add(line)
        Row(verticalAlignment = Alignment.CenterVertically) {
            Checkbox(task.state == "x", { change(lines.changed(i, task.line(if (it) "x" else " ")).joinToString("\n")) })
            Text(task.text, Modifier.weight(1f))
            TextButton(onClick = {
                pickDate(ctx, day, true) { change(lines.changed(i, task.line(">", it)).joinToString("\n")) }
            }) { Text(task.due?.toString()?.takeLast(5) ?: "延期") }
            TextButton(onClick = { change(lines.changed(i, task.line(if (task.state == "-") " " else "-")).joinToString("\n")) }) {
                Text(if (task.state == "-") "撤销" else "放弃")
            }
        }
    }
    Row(verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.weight(1f)) { Input(input, "添加任务") { input = it } }
        IconAction("添加", Icons.Default.Add) {
            if (input.isNotBlank()) { change((plan.trimEnd() + "\n- [ ] " + input.trim()).trimStart()); input = "" }
        }
    }
    if (pending.isNotEmpty()) TextButton(onClick = { carry(pending.joinToString("\n")) }) { Text("未完成项转入 A") }
}

private class PhotoStream(private val media: Media, private val name: String) : InputStream() {
    private var part = 0
    private var data = ByteArray(0)
    private var offset = 0
    private fun availablePart(): Boolean {
        if (offset < data.size) return true
        data = media.read(name, part) ?: return false
        part++
        offset = 0
        return data.isNotEmpty()
    }
    override fun read() = if (availablePart()) data[offset++].toInt() and 255 else -1
    override fun read(b: ByteArray, off: Int, len: Int): Int {
        if (len == 0) return 0
        if (!availablePart()) return -1
        val count = minOf(len, data.size - offset)
        data.copyInto(b, off, offset, offset + count)
        offset += count
        return count
    }
}

private fun Media.preview(name: String, edge: Int): Bitmap? {
    val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
    BitmapFactory.decodeStream(PhotoStream(this, name), null, options)
    val max = maxOf(options.outWidth, options.outHeight)
    if (max <= 0) return null
    options.inJustDecodeBounds = false
    while (max / options.inSampleSize.coerceAtLeast(1) > edge) {
        options.inSampleSize = options.inSampleSize.coerceAtLeast(1) * 2
    }
    val bitmap = BitmapFactory.decodeStream(PhotoStream(this, name), null, options) ?: return null
    val orientation = runCatching {
        ExifInterface(PhotoStream(this, name)).getAttributeInt(ExifInterface.TAG_ORIENTATION, 1)
    }.getOrDefault(1)
    val matrix = Matrix()
    when (orientation) {
        2 -> matrix.setScale(-1f, 1f)
        3 -> matrix.setRotate(180f)
        4 -> matrix.setScale(1f, -1f)
        5 -> { matrix.setRotate(90f); matrix.postScale(-1f, 1f) }
        6 -> matrix.setRotate(90f)
        7 -> { matrix.setRotate(270f); matrix.postScale(-1f, 1f) }
        8 -> matrix.setRotate(270f)
        else -> return bitmap
    }
    return Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true)
}

@Composable fun Photo(vm: DiaryModel, name: String, remove: (() -> Unit)? = null) {
    var enlarged by remember(name) { mutableStateOf(false) }
    var loaded by remember(name) { mutableStateOf(false) }
    val photo by produceState<Bitmap?>(null, name, enlarged) {
        value = withContext(vm.app.disk) {
            runCatching { vm.app.store.preview(name, if (enlarged) 1920 else 640) }.getOrNull()
        }
        loaded = true
    }
    val image = photo
    if (image != null) Image(image.asImageBitmap(), "日记图片",
        Modifier.fillMaxWidth().height(170.dp).clickable { enlarged = true })
    else if (loaded) TextButton(onClick = { enlarged = true }) { Text("无法预览，原始文件仍保留") }
    if (enlarged) Dialog(onDismissRequest = { enlarged = false }) {
        CardBlock {
            if (image != null) Image(image.asImageBitmap(), "大图", Modifier.fillMaxWidth().heightIn(max = 520.dp))
            if (remove != null) TextButton(onClick = { enlarged = false; remove() }) { Text("从日记移除") }
            TextButton(onClick = { enlarged = false }) { Text("关闭") }
        }
    }
}
