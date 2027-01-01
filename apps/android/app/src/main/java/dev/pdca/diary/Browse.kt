package dev.pdca.diary

import androidx.compose.runtime.*
import androidx.compose.material3.*
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.activity.compose.BackHandler
import kotlinx.coroutines.*
import java.time.LocalDate
import org.json.JSONObject
import org.json.JSONArray

private fun summary(days: List<Day>): String {
    val scores = days.mapNotNull { it.score }
    val tasks = days.flatMap { it.fields[0].lines().mapNotNull(Task::parse) }
    val mean = if (scores.isEmpty()) "—" else "%.1f".format(scores.average())
    val words = days.sumOf { day -> day.fields.sumOf { it.count { c -> !c.isWhitespace() } } }
    return "记录 ${days.count { it.recorded() }} 天   $words 字   均分 $mean   任务 ${tasks.count { it.state == "x" }}/${tasks.size}"
}

@Composable fun Browse(vm: DiaryModel) {
    val ctx = LocalContext.current
    var query by remember { mutableStateOf("") }
    var stars by remember { mutableStateOf(false) }
    var panel by remember { mutableIntStateOf(0) }
    var field by remember { mutableIntStateOf(0) }
    var pictures by remember { mutableStateOf(false) }
    val today = LocalDate.now()
    val notes by produceState<List<JSONObject>>(emptyList(), vm.data.books) {
        val ordinary = vm.data.books.filter { it.getString("salt").isEmpty() }.map { it.getString("id") }.toSet()
        value = withContext(vm.app.disk) {
            vm.app.store.rows("note").filter { !it.has("deleted") && it.getString("book") in ordinary }
        }
    }
    val days = remember(vm.data, query, stars, panel, field, pictures) {
        vm.data.days.values.filter { d ->
            val weather = vm.data.weather[d.date.toString()]
            val selected = displayOrder.getOrNull(field - 1)
            val photo = if (selected == null) d.photos.isNotEmpty() else d.photos.any { it.startsWith("${selected}_") }
            val all = d.fields + d.tags + listOf(d.date.toString(), d.mood, d.score?.toString().orEmpty(),
                d.weather, weather?.optString("place").orEmpty(), weather?.optString("summary").orEmpty())
            !d.removed && (!stars || d.favorite) && (!pictures || photo) &&
                (d.recorded() || d.fields[0].isNotBlank() || weather != null || d.weather.isNotBlank()) &&
                (panel != 3 || (d.date.year < today.year && d.date.month == today.month && d.date.dayOfMonth == today.dayOfMonth)) &&
                (if (selected == null) all.any { it.contains(query.trim(), true) }
                else (photo || d.fields[selected].isNotBlank()) && d.fields[selected].contains(query.trim(), true))
        }.sortedByDescending { it.date }
    }
    LazyColumn(Modifier.fillMaxSize().padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        item {
            ChipStrip(listOf("搜索", "月历", "统计", "往年今天"), panel) { panel = it }
            if (panel == 1) CalendarPanel(vm)
            Input(query, "搜索正文、日期、心情、分数、天气或地点") { query = it }
            ChipStrip(listOf("全部") + displayOrder.map { sections[it] }, field) { field = it }
            Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                FilterChip(stars, { stars = !stars }, { Text("收藏") })
                FilterChip(pictures, { pictures = !pictures }, { Text("有图片") })
                TextButton(onClick = { pickDate(ctx, vm.date) { vm.go(Page.Diary, it) } }) { Text("按日期补写") }
                TextButton(onClick = { vm.go(Page.Album) }) { Text("相册") }
            }
            if (panel == 2) Trends(days)
            Caption(summary(days))
        }
        if (panel == 0 && query.isNotBlank() && !pictures && !stars && field == 0) {
            items(notes.filter { (it.optString("title") + it.optString("content")).contains(query.trim(), true) }) { note ->
                CardBlock {
                    Heading("普通笔记 · " + note.optString("title"))
                    Text(note.optString("content"))
                }
            }
        }
        items(days) { day -> CardBlock {
            TextButton(onClick = { vm.go(Page.Diary, day.date) }) {
                Text("${if (day.favorite) "★ " else ""}${day.date}   ${day.score?.let { "$it 分" }.orEmpty()}   ${day.mood}")
            }
            Text(displayOrder.map { day.fields[it] }.filter(String::isNotBlank).joinToString("  ").take(120))
            if (day.tags.isNotEmpty()) Caption(day.tags.joinToString(" · "))
        } }
    }
}

@Composable fun Album(vm: DiaryModel) {
    val photos = remember(vm.data) { vm.data.days.values.sortedByDescending { it.date }.filterNot { it.removed }
        .flatMap { d -> d.photos.map { d.date to it } } }
    val gallery = remember(photos) { photos.map { it.second } }
    LazyColumn(Modifier.fillMaxSize().padding(16.dp)) {
        if (photos.isEmpty()) item { Caption("日记中添加的照片会出现在这里") }
        items(photos) { (date, name) ->
            TextButton(onClick = { vm.go(Page.Diary, date) }) { Text(date.toString()) }
            Photo(vm, name, gallery)
        }
    }
}

@Composable fun History(vm: DiaryModel) {
    var trash by remember { mutableStateOf(vm.entry.removed) }
    var confirm by remember { mutableStateOf(false) }
    val date = vm.date
    val rows by produceState<List<JSONObject>>(emptyList(), trash) {
        value = withContext(vm.app.disk) { vm.app.store.rows("history").filter {
            if (trash) it.optBoolean("trash") else it.getString("owner") == date.toString()
        }.sortedByDescending { it.getLong("time") } }
    }
    var compare by remember { mutableStateOf<Day?>(null) }
    fun restore(day: Day) = vm.runJob({ vm.go(Page.Diary, day.date) }) { save(day, true) }
    LazyColumn(Modifier.fillMaxSize().padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        item {
            Heading(date.toString())
            Row {
                FilterChip(trash, { trash = !trash }, { Text("全部回收站") })
                if (!vm.entry.removed) TextButton(onClick = { confirm = true }) { Text("删除当天日记") }
            }
            Caption("本机版本保留 30 天")
        }
        items(rows) { r ->
            val d = Day.parse(r.getJSONObject("value"))
            CardBlock {
                Heading("${d.date} · ${d.score ?: 0} 分")
                Caption(java.util.Date(r.getLong("time")).toString())
                displayOrder.filter { d.fields[it].isNotEmpty() }.forEach { Text(sections[it] + "  " + d.fields[it]) }
                d.photos.forEach { Photo(vm, it) }
                TextButton(onClick = { compare = d }) { Text("对比并恢复") }
            }
        }
    }
    compare?.let { past ->
        val current = vm.data.days[past.date] ?: Day(past.date)
        Ask("恢复 ${past.date} 的版本？", { compare = null }, { restore(past) }) {
            for (i in displayOrder) if (current.fields[i] != past.fields[i]) {
                Heading(sections[i])
                Caption("当前  " + current.fields[i].ifBlank { "空" })
                Text("恢复后  " + past.fields[i].ifBlank { "空" })
            }
            Caption("分数 ${current.score ?: "未评"} → ${past.score ?: "未评"}，图片 ${current.photos.size} → ${past.photos.size}")
            Caption("心情与标签  ${past.mood} ${past.tags.joinToString()}")
        }
    }
    if (confirm) Ask("删除当天日记？", { confirm = false }, {
        restore(Day(date, manual = true, removed = true))
    }) { Text("可从回收站恢复。天气和隐私日记单独保留。") }
}

@Composable fun Reviews(vm: DiaryModel) {
    var kind by remember { mutableStateOf("week") }
    var date by remember { mutableStateOf(vm.date) }
    val ctx = LocalContext.current
    val start = when (kind) {
        "week" -> date.with(java.time.DayOfWeek.MONDAY)
        "month" -> date.withDayOfMonth(1)
        else -> date.withDayOfYear(1)
    }
    fun shift(n: Long) = when (kind) {
        "week" -> start.plusWeeks(n)
        "month" -> start.plusMonths(n)
        else -> start.plusYears(n)
    }
    val next = shift(1)
    key(kind, start) {
        val uid = "$kind:$start"
        var fields by remember { mutableStateOf(List(4) { "" }) }
        var manual by remember { mutableStateOf(false) }
        var priorAction by remember { mutableStateOf("") }
        var loaded by remember { mutableStateOf(false) }
        LaunchedEffect(uid) {
            val (row, previous) = withContext(vm.app.disk) {
                vm.app.store.get("review", uid) to vm.app.store.get("review", "$kind:${shift(-1)}")
            }
            manual = row?.optInt("manual") == 1
            fields = row?.list("fields") ?: fields
            priorAction = previous?.list("fields")?.get(3).orEmpty()
            if (!manual) fields = fields.changed(0, priorAction)
            loaded = true
        }
        Sheet {
            Row {
                listOf("week","month","year").forEachIndexed { i, k ->
                    FilterChip(kind == k, { kind = k }, { Text(listOf("周复盘","月复盘","年复盘")[i]) })
                }
            }
            Row {
                TextButton(onClick = { date = shift(-1) }) { Text("上期") }
                TextButton(onClick = { pickDate(ctx, date) { date = it } }) { Text("$start 起") }
                TextButton(enabled = next <= LocalDate.now(), onClick = { date = next }) { Text("下期") }
            }
            val period = vm.data.days.values.filter { it.date >= start && it.date < next && !it.removed }
            Caption(summary(period))
            var chart by remember { mutableStateOf(false) }
            TextButton(onClick = { chart = !chart }) { Text(if (chart) "收起统计" else "本期趋势和分布") }
            if (chart) Trends(period)
            if (priorAction.isNotBlank()) CardBlock {
                Heading("上期改进跟踪")
                val plan = fields[0].lines().mapNotNull(Task::parse).associateBy { it.text }
                for (line in priorAction.lines().filter { it.isNotBlank() }) {
                    val task = Task.parse(line)
                    if (task == null) Caption("手动对照 · $line") else {
                        val state = when (plan[task.text]?.state) {
                            "x" -> "已完成"
                            "-" -> "已放弃"
                            ">" -> "已延期"
                            " " -> "待完成"
                            else -> "未列入"
                        }
                        Caption("$state · ${task.text}")
                    }
                }
            }
            if (loaded) fields.forEachIndexed { i, text -> CardBlock {
                Heading(sections[i])
                fun update(value: String) {
                    fields = fields.changed(i, value)
                    if (i == 0) manual = true
                    val row = json("kind" to kind, "start" to start.toString(), "fields" to fields,
                        "manual" to if (manual) 1 else 0)
                    vm.secureWrite(ByteArray(0)) { put("review", uid, row) }
                }
                if (i == 0 && kind != "year") {
                    if (kind == "week") ParentGoals(vm, "month", date.withDayOfMonth(1), text, ::update)
                    else ParentGoals(vm, "year", date.withDayOfYear(1), text, ::update)
                }
                if (i == 0) text.lines().forEachIndexed taskLine@ { index, line ->
                    val task = Task.parse(line) ?: return@taskLine
                    if (task.state in listOf(" ", "x")) Row(verticalAlignment = androidx.compose.ui.Alignment.CenterVertically) {
                        Checkbox(task.state == "x", { checked ->
                            update(text.lines().changed(index, task.line(if (checked) "x" else " ")).joinToString("\n"))
                        })
                        Text(task.text)
                    }
                }
                Writing(vm, text, if (i == 0 && !manual) "自动继承上期改进" else "写下本期复盘…", ::update)
            } }
        }
    }
}
