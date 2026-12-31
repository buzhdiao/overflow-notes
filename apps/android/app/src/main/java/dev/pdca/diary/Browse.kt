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
    return "记录 ${days.count { it.recorded() }} 天   均分 $mean   任务 ${tasks.count { it.state == "x" }}/${tasks.size}"
}

@Composable fun Browse(vm: DiaryModel) {
    val ctx = LocalContext.current
    var query by remember { mutableStateOf("") }
    var stars by remember { mutableStateOf(false) }
    val days = remember(vm.data, query, stars) {
        vm.data.days.values.filter { d ->
            !d.removed && (!stars || d.favorite) && (d.recorded() || d.fields[0].isNotBlank()) &&
            (d.fields + d.tags + listOf(d.date.toString(), d.mood, d.score?.toString().orEmpty())).any { it.contains(query.trim(), true) }
        }.sortedByDescending { it.date }
    }
    LazyColumn(Modifier.fillMaxSize().padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        item {
            Input(query, "搜索正文、日期、标签、心情或分数") { query = it }
            Row {
                FilterChip(stars, { stars = !stars }, { Text("只看收藏") })
                TextButton(onClick = { pickDate(ctx, vm.date) { vm.go(Page.Diary, it) } }) { Text("按日期补写") }
                TextButton(onClick = { vm.go(Page.Album) }) { Text("相册") }
            }
            Caption(summary(days))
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
    LazyColumn(Modifier.fillMaxSize().padding(16.dp)) {
        if (photos.isEmpty()) item { Caption("日记中添加的照片会出现在这里") }
        items(photos) { (date, name) ->
            TextButton(onClick = { vm.go(Page.Diary, date) }) { Text(date.toString()) }
            Photo(vm, name)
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
                TextButton(onClick = { restore(d) }) { Text("恢复此版本") }
            }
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
        var loaded by remember { mutableStateOf(false) }
        LaunchedEffect(uid) {
            val (row, previous) = withContext(vm.app.disk) {
                vm.app.store.get("review", uid) to vm.app.store.get("review", "$kind:${shift(-1)}")
            }
            manual = row?.optInt("manual") == 1
            fields = row?.list("fields") ?: fields
            if (!manual && previous != null) fields = fields.changed(0, previous.list("fields")[3])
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
            Caption(summary(vm.data.days.values.filter { it.date >= start && it.date < next && !it.removed }))
            if (loaded) fields.forEachIndexed { i, text -> CardBlock {
                Heading(sections[i])
                Writing(vm, text, if (i == 0 && !manual) "自动继承上期改进" else "写下本期复盘…") {
                    fields = fields.changed(i, it)
                    if (i == 0) manual = true
                    val row = json("kind" to kind, "start" to start.toString(), "fields" to fields,
                        "manual" to if (manual) 1 else 0)
                    vm.secureWrite(ByteArray(0)) { put("review", uid, row) }
                }
            } }
        }
    }
}
