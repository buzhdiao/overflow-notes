package dev.pdca.diary

import androidx.compose.runtime.*
import androidx.compose.material3.*
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.Alignment
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.text.style.TextAlign
import java.time.LocalDate
import java.time.YearMonth
import kotlinx.coroutines.*

fun streak(dates: Set<LocalDate>, end: LocalDate): Int {
    var day = end
    var span = 0
    while (day in dates) { span++; day = day.minusDays(1) }
    return span
}

@Composable fun CalendarPanel(vm: DiaryModel) {
    val today = LocalDate.now()
    var month by remember { mutableStateOf(YearMonth.from(vm.date)) }
    val recorded = remember(vm.data) { vm.data.days.filterValues { it.recorded() }.keys }
    val leading = month.atDay(1).dayOfWeek.value - 1
    CardBlock {
        Row(verticalAlignment = Alignment.CenterVertically) {
            TextButton(onClick = { month = month.minusMonths(1) }) { Text("上月") }
            Text("${month.year} 年 ${month.monthValue} 月", Modifier.weight(1f), textAlign = TextAlign.Center)
            TextButton(enabled = month < YearMonth.from(today), onClick = { month = month.plusMonths(1) }) { Text("下月") }
        }
        Row { "一二三四五六日".forEach { Text(it.toString(), Modifier.weight(1f), textAlign = TextAlign.Center) } }
        for (week in 0 until (leading + month.lengthOfMonth() + 6) / 7) {
            Row {
                for (weekday in 0..6) {
                    val n = week * 7 + weekday + 1 - leading
                    val date = month.atDay(1).plusDays(n.toLong() - 1)
                    Box(Modifier.weight(1f).height(44.dp), contentAlignment = Alignment.Center) {
                        if (n in 1..month.lengthOfMonth()) {
                            val selected = date == vm.date
                            val color = MaterialTheme.colorScheme
                            Column(Modifier.fillMaxSize().background(if (selected) color.secondaryContainer else Color.Transparent,
                                MaterialTheme.shapes.small).clickable(enabled = date <= today) { vm.go(Page.Diary, date) },
                                horizontalAlignment = Alignment.CenterHorizontally) {
                                Text(n.toString(), color = if (date > today) color.outline else color.onSurface)
                                if (date in recorded) Text(vm.data.days[date]?.score?.toString() ?: "●",
                                    fontSize = 11.sp, lineHeight = 12.sp, color = color.primary)
                            }
                        }
                    }
                }
            }
        }
        Caption("日期下方为分数，圆点表示已记录但未评分。连续记录 ${streak(recorded, today)} 天")
        TextButton(onClick = { month = YearMonth.from(today); vm.go(Page.Diary, today) }) { Text("回到今天") }
    }
}

@Composable fun Trends(days: List<Day>) {
    val sorted = remember(days) { days.filter { it.score != null }.sortedBy { it.date } }
    if (sorted.isEmpty()) { Caption("当前范围内暂无评分"); return }
    val ink = MaterialTheme.colorScheme.primary
    val guide = MaterialTheme.colorScheme.outlineVariant
    val first = sorted.first().date.toEpochDay()
    val range = maxOf(1L, sorted.last().date.toEpochDay() - first)
    CardBlock {
        Heading("分数趋势 · ${sorted.size} 次评分")
        Caption("${sorted.first().date} 至 ${sorted.last().date}  ·  0–100 分")
        Canvas(Modifier.fillMaxWidth().padding(6.dp).height(105.dp)) {
            for (n in 0..4) drawLine(guide, Offset(0f, size.height*n/4), Offset(size.width, size.height*n/4))
            var last: Offset? = null
            for (d in sorted) {
                val point = Offset(size.width * (d.date.toEpochDay()-first) / range, size.height * (1f - d.score!!/100f))
                last?.let { drawLine(ink, it, point, 2.dp.toPx()) }
                drawCircle(ink, 2.5.dp.toPx(), point)
                last = point
            }
        }
        Heading("分数分布")
        for (band in listOf(0..59, 60..69, 70..79, 80..89, 90..100)) {
            val count = sorted.count { it.score!! in band }
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("${band.first}–${band.last}", Modifier.width(70.dp))
                LinearProgressIndicator({ count.toFloat()/sorted.size }, Modifier.weight(1f))
                Text("  $count 天", Modifier.width(66.dp), textAlign = TextAlign.End)
            }
        }
    }
}

@Composable fun ChipStrip(labels: List<String>, selected: Int, choose: (Int) -> Unit) {
    Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        labels.forEachIndexed { index, text -> FilterChip(index == selected, { choose(index) }, { Text(text) }) }
    }
}

@Composable fun ParentGoals(vm: DiaryModel, kind: String, start: LocalDate, current: String, update: (String) -> Unit) {
    val source by produceState("", kind, start) {
        value = withContext(vm.app.disk) {
            val row = vm.app.store.get("review", "$kind:$start")
            val prior = shiftReview(kind, start, -1)
            reviewFields(row, vm.app.store.get("review", "$kind:$prior")).first()
        }
    }
    val tasks = source.lines().mapNotNull(Task::parse).filter { it.state == " " }
    if (tasks.isEmpty()) return
    var open by remember { mutableStateOf(false) }
    val label = reviewKinds.getValue(kind)
    TextButton(onClick = { open = !open }) { Text("从${label}计划选取 · $start") }
    if (open) tasks.forEach { task ->
        val added = appendGoals(current, task.line())
        TextButton(enabled = added != current && !vm.busy, onClick = { update(added) }) {
            Text((if (added == current) "已添加  " else "＋  ") + task.text)
        }
    }
}

internal fun metricSeries(days: List<Day>, field: String = "") =
    days.asSequence().filterNot { it.removed }.sortedBy { it.date }
        .flatMap { day -> day.layout.custom.asSequence()
            .filter { it.stats && (field.isEmpty() || field == it.id) && it.text.isNotBlank() }
            .map { day.date to it } }
        .groupBy { (_, item) -> Triple(item.id, item.kind, item.unit) }

@Composable fun MetricSummary(days: List<Day>, field: String = "") {
    val series = remember(days, field) { metricSeries(days, field) }
    val ink = MaterialTheme.colorScheme.primary
    for ((_, records) in series) {
        val item = records.last().second
        val numbers = records.mapNotNull { (day, value) ->
            value.text.toDoubleOrNull()?.takeIf { it.isFinite() }?.let { day.toEpochDay() to it }
        }
        if (item.kind !in listOf("number","rating","progress","habit","mood","check")) continue
        CardBlock {
            Heading("${item.title} · ${records.size} 次记录")
            when (item.kind) {
                "mood" -> Caption(records.groupingBy { it.second.text }.eachCount().entries
                    .sortedByDescending { it.value }.joinToString("   ") { "${it.key} ${it.value} 天" })
                "check" -> {
                    val tasks = records.flatMap { it.second.text.lines().mapNotNull(Task::parse) }
                    Caption("已完成 ${tasks.count { it.state == "x" }} / ${tasks.size} 项")
                }
                "habit" -> {
                    val done = records.filter { it.second.text == "1" }.mapTo(mutableSetOf()) { it.first }
                    Caption("完成 ${done.size} 天  ·  截至 ${records.last().first} 连续 ${streak(done, records.last().first)} 天")
                }
                else -> if (numbers.isNotEmpty()) {
                    val values = numbers.map { it.second }
                    val low = values.min()
                    val high = values.max()
                    val scale = maxOf(kotlin.math.abs(low), kotlin.math.abs(high), 1.0)
                    val span = high / scale - low / scale
                    val range = maxOf(1L, numbers.last().first - numbers.first().first)
                    fun fmt(value: Double) = "%.2f".format(value) + item.unit
                    Caption("均值 ${fmt(values.average())}  ·  最低 ${fmt(low)}  ·  最高 ${fmt(high)}")
                    Canvas(Modifier.fillMaxWidth().padding(6.dp).height(80.dp)) {
                        var last: Offset? = null
                        for ((day, number) in numbers) {
                            val fraction = if (span == 0.0) 0.5 else (high / scale - number / scale) / span
                            val point = Offset(size.width * (day - numbers.first().first) / range, size.height * fraction.toFloat())
                            last?.let { drawLine(ink, it, point, 2.dp.toPx()) }
                            drawCircle(ink, 3.dp.toPx(), point)
                            last = point
                        }
                    }
                    Caption("${records.first().first} 至 ${records.last().first}")
                }
            }
        }
    }
}
