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
            val prior = when (kind) {
                "week" -> start.minusWeeks(1)
                "month" -> start.minusMonths(1)
                else -> start.minusYears(1)
            }
            val priorAction = vm.app.store.get("review", "$kind:$prior")?.list("fields")?.get(3)
            if (row?.optInt("manual") != 1 && priorAction != null) priorAction else row?.list("fields")?.first().orEmpty()
        }
    }
    val tasks = source.lines().mapNotNull(Task::parse).filter { it.state == " " }
    if (tasks.isEmpty()) return
    var open by remember { mutableStateOf(false) }
    val label = when (kind) { "week" -> "周"; "month" -> "月"; else -> "年" }
    TextButton(onClick = { open = !open }) { Text("从${label}计划选取 · $start") }
    if (open) tasks.forEach { task ->
        val added = appendGoals(current, task.line())
        TextButton(enabled = added != current && !vm.busy, onClick = { update(added) }) {
            Text((if (added == current) "已添加  " else "＋  ") + task.text)
        }
    }
}
