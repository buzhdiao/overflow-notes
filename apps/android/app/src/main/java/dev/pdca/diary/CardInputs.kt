package dev.pdca.diary

import android.app.TimePickerDialog
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import java.time.LocalTime
import java.util.Locale

internal val CardSpec.lines get() = when (height) { "compact" -> 1; "tall" -> 7; else -> 3 }

@Composable internal fun CardSurface(item: CardSpec, body: @Composable ColumnScope.() -> Unit) {
    val colors = MaterialTheme.colorScheme
    val tint = when (item.color) {
        "blue" -> Color(0xff347ec4)
        "green" -> Color(0xff24996b)
        "orange" -> Color(0xffe08025)
        "purple" -> Color(0xff9250ce)
        else -> colors.surface
    }
    Surface(Modifier.fillMaxWidth(), shape = RoundedCornerShape(20.dp),
        color = lerp(colors.surface, tint, 0.12f), contentColor = colors.onSurface) {
        Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp), content = body)
    }
}

@Composable internal fun CustomCard(vm: DiaryModel, item: CardSpec, value: String, update: (String) -> Unit) {
    val hint = if (vm.data.settings["hints"] == "0") "" else item.hint
    if (hint.isNotBlank() && item.kind !in spokenKinds) Caption(hint)
    when (item.kind) {
        "photo" -> {
            WritingSized(vm, value, "照片说明（可选）", 1, update)
        }
        "habit" -> ChipStrip(listOf("未填写", "未完成", "已完成"), listOf("", "0", "1").indexOf(value)) {
            update(listOf("", "0", "1")[it])
        }
        "number", "rating", "progress" -> {
            val bounded = item.kind != "number"
            var input by remember { mutableStateOf(value) }
            var accepted by remember { mutableStateOf(value) }
            LaunchedEffect(value) {
                if (value != accepted) { input = value; accepted = value }
            }
            val invalid = input != accepted
            OutlinedTextField(input, { raw ->
                input = raw
                val n = raw.toDoubleOrNull()
                if (raw.isEmpty() || (raw.matches(Regex("-?[0-9]+(?:[.][0-9]+)?")) &&
                    n != null && n.isFinite() && (!bounded || n in 0.0..100.0))) {
                    accepted = raw
                    update(raw)
                }
            }, Modifier.fillMaxWidth(), enabled = !vm.busy, singleLine = true,
                label = { Text(if (bounded) "0 到 100" else "输入数值") },
                suffix = { Text(item.unit) }, isError = invalid,
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal))
            if (invalid) Caption(if (bounded) "仅保存 0 到 100 的数值" else "请补全数字后保存")
            if (bounded) Slider(value.toFloatOrNull() ?: 0f, {
                val number = it.toInt().toString()
                input = number; accepted = number; update(number)
            }, valueRange = 0f..100f, steps = 99)
        }
        "time" -> {
            val context = LocalContext.current
            Row(verticalAlignment = Alignment.CenterVertically) {
                FilledTonalButton(onClick = {
                    val now = runCatching { LocalTime.parse(value) }.getOrElse { LocalTime.now() }
                    TimePickerDialog(context, { _, h, m -> update(String.format(Locale.ROOT, "%02d:%02d", h, m)) },
                        now.hour, now.minute, true).show()
                }) { Text(value.ifBlank { "选择时间" }) }
                if (value.isNotEmpty()) TextButton(onClick = { update("") }) { Text("清空") }
            }
        }
        else -> {
            if (item.kind == "mood") {
                val moods = listOf("愉快", "平静", "疲惫", "焦虑", "低落")
                ChipStrip(moods, moods.indexOf(value)) { update(moods[it]) }
            }
            if (item.kind == "check") {
                val lines = value.lines()
                lines.forEachIndexed { index, line ->
                    val task = Task.parse(line) ?: return@forEachIndexed
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Checkbox(task.state == "x", {
                            update(lines.changed(index, task.line(if (it) "x" else " ")).joinToString("\n"))
                        })
                        Text(task.text)
                    }
                }
                TextButton(onClick = { update(value + if (value.isBlank()) "- [ ] " else "\n- [ ] ") }) {
                    Text("＋ 添加清单行")
                }
            }
            val placeholder = hint.ifBlank { when (item.kind) {
                "question" -> "写下你的回答"
                "table" -> "每行一条，用 | 分隔列"
                "check" -> "- [ ] 要完成的事"
                "link" -> "每行一条链接"
                else -> "开始记录…"
            } }
            WritingSized(vm, value, placeholder, item.lines, update)
            if (item.kind == "table" && value.isNotBlank()) {
                val rows = value.lines().map { it.split('|') }
                Row(Modifier.horizontalScroll(rememberScrollState())) {
                    repeat(rows.maxOf { it.size }.coerceAtMost(16)) { i ->
                        Column {
                            rows.take(30).forEach { row ->
                                Text(row.getOrNull(i).orEmpty().trim(), Modifier.width(112.dp).padding(6.dp), maxLines = 1)
                                HorizontalDivider(Modifier.width(112.dp))
                            }
                        }
                    }
                }
                Caption("预览最多 30 行、16 列，完整内容保留在上方。")
            }
        }
    }
}
