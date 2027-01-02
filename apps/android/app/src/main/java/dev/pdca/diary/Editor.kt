package dev.pdca.diary

import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.text.input.ImeAction
import android.app.Activity
import android.app.DatePickerDialog
import android.content.Intent
import android.speech.RecognizerIntent
import android.text.format.DateFormat
import androidx.activity.compose.BackHandler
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
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInParent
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
    val library = vm.data.settings["cardLibrary"].orEmpty()
    val yesterday = vm.data.days[vm.date.minusDays(1)]
    val current = vm.entry
    val preview = remember(current, library, yesterday) {
        runCatching { bindCards(current, current, library, yesterday) }
    }
    val d = preview.getOrDefault(current)
    val snapshot = remember(d.cards) { CardSnapshot.parse(d.cards) }
    val template = snapshot.template
    var manager by remember { mutableStateOf(false) }
    var focusCard by remember { mutableStateOf<String?>(null) }
    var edits by remember { mutableStateOf(CardEdits()) }
    fun changeText(id: String, next: Day) {
        if (vm.busy || vm.locked) return
        edits = edits.recorded(id, d, next, android.os.SystemClock.elapsedRealtime())
        vm.change(next)
    }
    fun step(redo: Boolean) {
        if (vm.busy || vm.locked) return
        runCatching { edits.step(d, redo) }.onSuccess { (value, stack) ->
            vm.change(value, true)
            edits = stack
            focusCard = null
        }.onFailure {
            edits = CardEdits()
            vm.say("卡片已更改，请在历史版本中查看此前内容")
        }
    }
    var quickEntry by remember { mutableStateOf(false) }
    BackHandler(enabled = focusCard != null) { focusCard = null }
    if (quickEntry) {
        var note by remember { mutableStateOf("") }
        Ask("快速随笔", { quickEntry = false }, {
            if (!vm.busy && note.isNotBlank()) {
                val time = LocalTime.now().format(DateTimeFormatter.ofPattern("HH:mm"))
                val updated = listOf(d.fields[4], "$time  ${note.trim()}").filter(String::isNotBlank).joinToString("\n")
                runCatching { d.revealField(4, updated) }.onSuccess {
                    changeText("4", it)
                    quickEntry = false
                    focusCard = null
                }.onFailure { vm.say("布局空间不足，请先在模板中添加随笔") }
            }
        }) {
            Caption("将附带当前时间追加到 ${d.date} 的随笔。")
            Writing(vm, note, "记录此刻…") { note = it }
        }
    }
    var hidden by remember { mutableStateOf(false) }
    var lastApplied by remember { mutableStateOf<Day?>(null) }
    var undo by remember { mutableStateOf<Day?>(null) }
    val scroll = rememberScrollState()
    val scope = rememberCoroutineScope()
    val positions = remember { mutableMapOf<String, Int>() }
    val folded = remember(template.id, template.version) { mutableStateMapOf<String, Boolean>() }
    val groups = remember(template.id, template.version) { mutableStateMapOf<String, Boolean>() }
    fun apply(value: Day) {
        if (vm.busy) return
        focusCard = null
        edits = CardEdits()
        undo = d
        lastApplied = value
        vm.change(value, true)
        folded.clear()
        groups.clear()
    }
    fun alter(item: CardSpec, hide: Boolean) {
        val next = template.copy(items = template.items.map { if (it.id == item.id) item.copy(hidden = hide) else it })
        runCatching { snapshot.copy(template = next).encode() }
            .onSuccess { apply(d.copy(cards = it)) }.onFailure { vm.say("卡片内容过长，请精简后重试") }
    }
    if (manager) CardManager(vm, { manager = false }, ::apply)
    if (hidden) Ask("已隐藏的卡片", { hidden = false }, { hidden = false }) {
        Caption("隐藏仅改变布局，内容仍可搜索并会随日记导出。")
        template.items.filter { it.hidden }.forEach { item ->
            TextButton(onClick = { alter(item, false); hidden = false }) { Text("恢复 · " + item.label) }
        }
    }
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
    Column(Modifier.fillMaxSize().verticalScroll(scroll).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            IconAction("前一天", Icons.AutoMirrored.Filled.ArrowBack) { vm.go(Page.Diary, vm.date.minusDays(1)) }
            Text(vm.date.format(DateTimeFormatter.ofPattern("yyyy 年 M 月 d 日  E", Locale.CHINA)),
                Modifier.weight(1f).pointerInput(vm.date) {
                    var delta = 0f
                    detectHorizontalDragGestures(onDragStart = { delta = 0f }, onDragEnd = {
                        if (kotlin.math.abs(delta) > 52.dp.toPx()) vm.go(Page.Diary, vm.date.plusDays(if (delta > 0) -1 else 1))
                    }) { _, dx -> delta += dx }
                }.clickable { pickDate(ctx, vm.date) { vm.go(Page.Diary, it) } },
                fontSize = 18.sp, fontWeight = FontWeight.Bold)
            if (vm.date < LocalDate.now()) {
                TextButton(onClick = { vm.go(Page.Diary, LocalDate.now()) }) { Text("今天") }
                IconAction("后一天", Icons.AutoMirrored.Filled.ArrowForward) { vm.go(Page.Diary, vm.date.plusDays(1)) }
            }
        }
        Surface(shape = RoundedCornerShape(22.dp), color = MaterialTheme.colorScheme.primary, contentColor = MaterialTheme.colorScheme.onPrimary) {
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
                        Icon(Icons.Default.Star, "收藏", tint = if (d.favorite) Color(0xffffd88c) else MaterialTheme.colorScheme.onPrimary.copy(.55f))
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
        Row(Modifier.horizontalScroll(rememberScrollState()), verticalAlignment = Alignment.CenterVertically) {
            if (focusCard != null) {
                FilledTonalButton(onClick = { focusCard = null }) { Text("退出专注") }
            }
            TextButton(onClick = { quickEntry = true }) { Text("＋ 快速随笔") }
            FilledTonalButton(onClick = { manager = true }) { Text("模板 · " + template.name) }
            val count = template.items.count { it.hidden }
            if (count > 0) TextButton(onClick = { hidden = true }) { Text("隐藏 $count") }
            val previous = undo
            if (previous != null) TextButton(onClick = {
                // Layout undo preserves edits made since the switch, including newly filled cards.
                val restored = runCatching {
                    if (vm.entry == lastApplied) previous
                    else d.applyCards(CardSnapshot.parse(previous.cards).template, yesterday, initialize = false)
                }
                restored.onSuccess { vm.change(it, true); edits = CardEdits(); focusCard = null; undo = null; folded.clear(); groups.clear() }
                    .onFailure { vm.say("保留现有内容后超出限制，无法撤销") }
            }) { Text("撤销布局") }
        }
        if (preview.isFailure) Caption("模板库或初始值无效，请在模板管理中修正。")
        val visible = template.items.filter { !it.hidden && (focusCard == null || it.id == focusCard) }
        Row(Modifier.horizontalScroll(rememberScrollState())) {
            TextButton(enabled = edits.past.isNotEmpty() && !vm.busy, onClick = { step(false) }) { Text("撤销输入") }
            TextButton(enabled = edits.future.isNotEmpty() && !vm.busy, onClick = { step(true) }) { Text("重做") }
            if (visible.size > 1) {
                TextButton(onClick = {
                    for (item in visible) {
                        val body = item.builtin?.let { d.fields[it] } ?: snapshot.values[item.id].orEmpty()
                        if (body.isBlank() && d.photosFor(item).isEmpty()) folded[item.id] = true
                    }
                }) { Text("折叠空卡") }
                TextButton(onClick = {
                    groups.clear()
                    visible.forEach { folded[it.id] = false }
                }) { Text("展开全部") }
            }
        }
        if (visible.isEmpty()) Caption("暂无显示的卡片，请恢复隐藏卡片或选择模板。")
        Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            if (visible.size > 1) visible.forEach { item ->
                AssistChip(onClick = {
                    groups[item.group] = false
                    folded[item.id] = false
                    scope.launch {
                        withFrameNanos { }
                        positions[item.id]?.let { scroll.animateScrollTo(it.coerceAtLeast(0)) }
                    }
                }, label = { Text(item.label) })
            }
        }
        visible.forEachIndexed { index, item ->
            key(item.id) {
                if (item.group.isNotBlank() && visible.getOrNull(index - 1)?.group != item.group) {
                    TextButton(onClick = { groups[item.group] = groups[item.group] != true }) {
                        Text((if (groups[item.group] == true) "▸ " else "▾ ") + item.group)
                    }
                }
                if (groups[item.group] != true || item.group.isBlank()) Box(
                    Modifier.fillMaxWidth().onGloballyPositioned { positions[item.id] = it.positionInParent().y.toInt() }
                ) {
                    val collapsed = folded[item.id] ?: item.collapsed
                    val i = item.builtin
                    val value = i?.let { d.fields[it] } ?: snapshot.values[item.id].orEmpty()
                    CardSurface(item) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Box(Modifier.weight(1f).clickable { folded[item.id] = !collapsed }.padding(vertical = 8.dp)) {
                                Heading((if (collapsed) "▸ " else "▾ ") + item.label)
                            }
                            if (focusCard == null) TextButton(onClick = {
                                folded[item.id] = false
                                focusCard = item.id
                                scope.launch { scroll.animateScrollTo(0) }
                            }) { Text("专注") }
                            TextButton(onClick = { alter(item, true) }) { Text("隐藏") }
                        }
                        if (!collapsed) Row {
                            if (i == 4) TextButton(onClick = {
                                folded[item.id] = false
                                val now = LocalTime.now().format(DateTimeFormatter.ofPattern("HH:mm"))
                                changeText(item.id, d.edit(i, value + (if (value.isBlank()) "" else "\n") + "$now  "))
                            }) { Text("时间") }
                            TextButton(onClick = {
                                folded[item.id] = false
                                vm.inputSection = i ?: 4
                                vm.inputCard = if (i == null) item.id else ""
                                vm.inputDay = vm.date
                                actions.photo(PickVisualMediaRequest(PickVisualMedia.ImageOnly))
                            }) { Text("图片") }
                            if (item.kind in spokenKinds) TextButton(onClick = {
                                folded[item.id] = false
                                vm.inputSection = i ?: -1
                                vm.inputCard = if (i == null) item.id else ""
                                vm.inputDay = vm.date
                                runCatching { actions.voice(Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                                    .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                                    .putExtra(RecognizerIntent.EXTRA_LANGUAGE, "zh-CN")) }
                                    .onFailure { vm.say("请安装支持中文的系统语音服务") }
                            }) { Text("语音") }
                        }
                        if (collapsed) {
                            if (value.isNotBlank()) Caption(value.take(48))
                            return@CardSurface
                        }
                        if (item.carry == "reference") {
                            val prior = yesterdayText(item, yesterday)
                            if (prior.isNotBlank()) Caption("昨日参考 · $prior")
                        }
                        if (i == null) {
                            CustomCard(vm, item, value) { text ->
                                runCatching { snapshot.edit(d, item.id, text) }.onSuccess { changeText(item.id, it) }
                                    .onFailure { vm.say("请检查输入格式和卡片内容长度") }
                            }
                        } else {
                            if (i == 0 && !d.manual && value.isNotEmpty()) Caption("自动继承 · 编辑后独立保存")
                            val hint = if (vm.data.settings["hints"] == "0") "" else item.hint.ifBlank {
                                vm.data.settings["hint$i"].orEmpty().ifBlank { defaultHints[i] }
                            }
                            WritingSized(vm, value, hint, item.lines) { changeText(item.id, d.edit(i, it)) }
                            if (i == 0) Tasks(vm, value, vm.date, { changeText("0", d.edit(0, it)) }) { carry ->
                                val action = appendGoals(d.fields[3], carry)
                                runCatching { d.revealField(3, action) }.onSuccess { changeText("3", it) }
                                    .onFailure { vm.say("布局空间不足，请先添加改进栏目") }
                            }
                        }
                        d.photosFor(item).forEach { name ->
                            key(name) { Photo(vm, name, d.photos, editable = true) }
                        }
                    }
                }
            }
        }
        Caption("输入后自动保存  ·  ${d.wordCount()} 字")
    }
}

@Composable fun Writing(vm: DiaryModel, value: String, hint: String, change: (String) -> Unit) =
    WritingSized(vm, value, hint, 3, change)

@Composable internal fun WritingSized(vm: DiaryModel, value: String, hint: String, lines: Int, change: (String) -> Unit) {
    val size = vm.data.settings["font"]?.toIntOrNull() ?: 17
    val line = vm.data.settings["spacing"]?.toFloatOrNull() ?: 1.55f
    TextField(value, change, Modifier.fillMaxWidth(), enabled = !vm.busy, minLines = lines,
        placeholder = { Text(hint) }, textStyle = LocalTextStyle.current.copy(fontSize = size.sp,
            lineHeight = (size * line).sp, fontWeight = if (vm.data.settings["bold"] == "1") FontWeight.Bold else FontWeight.Normal),
        colors = TextFieldDefaults.colors(unfocusedContainerColor = MaterialTheme.colorScheme.background,
            focusedContainerColor = MaterialTheme.colorScheme.background,
            focusedIndicatorColor = Color.Transparent, unfocusedIndicatorColor = Color.Transparent),
        shape = RoundedCornerShape(12.dp))
}

@Composable fun Tasks(vm: DiaryModel, plan: String, day: LocalDate, change: (String) -> Unit, carry: (String) -> Unit) {
    val ctx = LocalContext.current
    val draft = "task/$day"
    var input by remember(day) { mutableStateOf("") }
    var ready by remember(day) { mutableStateOf(false) }
    var dropping by remember { mutableIntStateOf(-1) }
    LaunchedEffect(day) {
        input = withContext(vm.app.disk) { vm.app.store.setting(draft) }
        ready = true
    }
    fun update(text: String) {
        input = text
        vm.app.scope.launch { runCatching { vm.app.store.set(draft, text) }.onFailure { vm.say("任务草稿保存失败") } }
    }
    fun add() {
        if (input.isNotBlank() && !vm.busy) {
            change(appendGoals(plan, "- [ ] " + input.trim()))
            update("")
        }
    }
    ParentGoals(vm, "week", day.with(DayOfWeek.MONDAY), plan, change)
    val lines = plan.lines()
    val pending = mutableListOf<String>()
    lines.forEachIndexed { i, line ->
        val task = Task.parse(line) ?: return@forEachIndexed
        if (task.state == " ") pending.add(line)
        Row(verticalAlignment = Alignment.CenterVertically) {
            Checkbox(task.state == "x", { change(lines.changed(i, task.line(if (it) "x" else " ")).joinToString("\n")) })
            Text(task.text + if (task.reason.isBlank()) "" else " · " + task.reason, Modifier.weight(1f))
            if (task.state == " ") TextButton(onClick = { carry(line) }) { Text("转入 A") }
            TextButton(onClick = {
                pickDate(ctx, day, true) { change(lines.changed(i, task.line(">", it)).joinToString("\n")) }
            }) { Text(task.due?.toString()?.takeLast(5) ?: "延期") }
            TextButton(onClick = {
                if (task.state == "-") change(lines.changed(i, task.line(" ")).joinToString("\n"))
                else dropping = i
            }) {
                Text(if (task.state == "-") "撤销" else "放弃")
            }
        }
    }
    if (dropping in lines.indices) {
        var reason by remember { mutableStateOf("") }
        Ask("放弃任务", { dropping = -1 }, {
            val task = Task.parse(lines[dropping])
            if (task != null) {
                val suffix = if (reason.isBlank()) "" else " 〔放弃：${reason.trim()}〕"
                change(lines.changed(dropping, task.line("-") + suffix).joinToString("\n"))
            }
            dropping = -1
        }) { Input(reason, "原因（可选）") { reason = it } }
    }
    OutlinedTextField(input, ::update, Modifier.fillMaxWidth(), enabled = ready && !vm.busy,
        singleLine = true, label = { Text("添加任务") },
        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
        keyboardActions = KeyboardActions(onDone = { add() }),
        trailingIcon = { IconAction("添加", Icons.Default.Add, ::add) })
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

@Composable fun Photo(vm: DiaryModel, name: String, gallery: List<String> = listOf(name), editable: Boolean = false) {
    var selected by remember(name) { mutableStateOf<String?>(null) }
    Preview(vm, name, 640, Modifier.fillMaxWidth().height(170.dp).clickable { selected = name })
    val current = selected ?: return
    val index = gallery.indexOf(current)
    if (index < 0) return
    Dialog(onDismissRequest = { selected = null }) {
        CardBlock {
            val active = vm.entry
            val owner = if (editable) active.photoOwner(current) else null
            val custom = if (editable) active.layout.custom.filterNot { it.hidden } else emptyList()
            val sectionTitle = active.layout.custom.find { it.id == owner }?.title
                ?: if (editable) active.cardTitle(current.first().digitToInt()) else sections[current.first().digitToInt()]
            Caption("${index+1} / ${gallery.size} · $sectionTitle")
            Box(Modifier.weight(1f, fill = false)) {
                key(current) { Preview(vm, current, 1920, Modifier.fillMaxWidth().heightIn(max = 520.dp)) }
            }
            Row {
                TextButton(enabled = index > 0, onClick = { selected = gallery[index-1] }) { Text("上一张") }
                TextButton(enabled = index < gallery.lastIndex, onClick = { selected = gallery[index+1] }) { Text("下一张") }
                TextButton(onClick = { selected = null }) { Text("关闭") }
            }
            if (editable) {
                Caption("移动到栏目")
                ChipStrip(displayOrder.map { active.cardTitle(it) },
                    if (owner == null) displayOrder.indexOf(current.first().digitToInt()) else -1) { target ->
                    selected = null
                    val section = displayOrder[target]
                    if (section != current.first().digitToInt()) {
                        val date = vm.date
                        vm.runJob { movePicture(date, current, section) }
                    } else if (owner != null) {
                        runCatching { active.reassignCardPhoto(current, null) }
                            .onSuccess { vm.change(it, true) }.onFailure { vm.say("无法移入随笔，请检查卡片数量") }
                    }
                }
                if (current.startsWith("4_") && custom.isNotEmpty()) {
                    Caption("移动到自定义卡片")
                    ChipStrip(custom.map { it.title }, custom.indexOfFirst { it.id == owner }) { i ->
                        selected = null
                        runCatching { active.reassignCardPhoto(current, custom[i].id) }
                            .onSuccess { vm.change(it, true) }.onFailure { vm.say("无法移动图片") }
                    }
                }
                TextButton(onClick = {
                    selected = null
                    vm.change(active.keepPhotos(active.photos - current), true)
                }) { Text("从日记移除") }
            }
        }
    }
}

@Composable private fun Preview(vm: DiaryModel, name: String, edge: Int, modifier: Modifier) {
    var loaded by remember(name) { mutableStateOf(false) }
    val photo by produceState<Bitmap?>(null, name, edge) {
        value = withContext(vm.app.disk) { runCatching { vm.app.store.preview(name, edge) }.getOrNull() }
        loaded = true
    }
    val image = photo
    if (image != null) Image(image.asImageBitmap(), "日记图片", modifier)
    else Box(modifier, contentAlignment = Alignment.Center) { Caption(if (loaded) "无法预览，原始文件仍保留" else "读取中…") }
}
