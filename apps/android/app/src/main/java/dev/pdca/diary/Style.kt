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

import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle

val defaultHints = listOf("今天要完成什么？", "做了哪些事？", "哪些地方值得改进？", "留给明天的行动",
    "写下今天的琐事与心情…", "今天哪些事做得好？", "哪些地方没有达到预期？", "下次可以借鉴什么？")
data class Palette(val name: String, val primary: Color, val secondary: Color)
val palettes = listOf(
    Palette("松绿", accent, Color(0xff98612f)),
    Palette("星夜紫", Color(0xffC4B5FD), Color(0xff67E8F9)),
    Palette("长春花荧光", Color(0xff53579E), Color(0xffE6EC12)),
    Palette("孔雀浅驼", Color(0xff0D7E9E), Color(0xffD7B9A1)),
    Palette("琉璃葡红", Color(0xff2C5CA5), Color(0xff7C2028)),
    Palette("深灰绿橘", Color(0xff185A56), Color(0xffFD742D)),
    Palette("山欢深蓝", Color(0xffCAA73A), Color(0xff0B416F)),
    Palette("萌绿苍粉", Color(0xff7BA67F), Color(0xffD27A9B)),
    Palette("青紫利灰", Color(0xff7A65B4), Color(0xff86817E)),
    Palette("真朱薄花", Color(0xffF08294), Color(0xff7C90A2)),
    Palette("爱马仕深灰", Color(0xffFE8113), Color(0xff363636)),
    Palette("蒂芙尼淡黄", Color(0xff67D2C2), Color(0xffFFDE81)),
    Palette("普鲁斯金", Color(0xff003152), Color(0xffB68E76)),
    Palette("牛油果灰", Color(0xff7FA91F), Color(0xffA8ABB0)),
    Palette("青紫飘蓝", Color(0xff9E72C3), Color(0xff7AA5D7)),
    Palette("马尔斯玫瑰", Color(0xff01847F), Color(0xffF9D2E4)),
    Palette("靛蓝赭香", Color(0xff0C5670), Color(0xffEDB79C)),
    Palette("幽绿春景", Color(0xff56765E), Color(0xffCBDA99)),
    Palette("克莱因蓝橙", Color(0xff022A99), Color(0xffFC8416)),
    Palette("黛蓝藕荷", Color(0xff425066), Color(0xffE4C6D0)),
    Palette("扁豆桃美", Color(0xff9F899E), Color(0xffF2EEEB)),
    Palette("皇家碧落", Color(0xff28517F), Color(0xffC7E1FA)),
    Palette("铜绿蒸栗", Color(0xff549688), Color(0xffF4EAC5)),
    Palette("捣蓝清水", Color(0xff113056), Color(0xff91CFD5)),
    Palette("炭黑甜酷粉", Color(0xff1A1A1D), Color(0xffE6397C)),
    Palette("配色牙色", Color(0xffED9874), Color(0xffE9EEB9)),
    Palette("深海奶白", Color(0xff122E8A), Color(0xffF5EFEA)),
    Palette("无白茶花红", Color(0xffF1DDDF), Color(0xffE72D48)),
)

fun ColorScheme.personalize(settings: Map<String, String>, dark: Boolean): ColorScheme {
    val selection = palettes.getOrNull(settings["theme"]?.toIntOrNull() ?: 0) ?: palettes.first()
    val paper = when (settings["paper"]) {
        "1" -> if (dark) Color(0xff28241d) else Color(0xfffff7e5)
        "2" -> if (dark) Color(0xff142720) else Color(0xffe5f3e7)
        else -> background
    }
    fun ink(color: Color): Color {
        var result = color
        repeat(12) {
            if (dark && result.luminance() < 0.42f) result = lerp(result, Color.White, 0.16f)
            if (!dark && result.luminance() > 0.15f) result = lerp(result, Color.Black, 0.16f)
        }
        return result
    }
    return copy(primary = ink(selection.primary), secondary = ink(selection.secondary),
        onPrimary = if (dark) Color.Black else Color.White, background = paper,
        secondaryContainer = lerp(surface, selection.secondary, 0.22f), onSecondaryContainer = onSurface)
}

@Composable fun StyleSettings(vm: DiaryModel) {
    val theme = vm.data.settings["theme"]?.toIntOrNull() ?: 0
    Caption("主题色")
    Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        palettes.forEachIndexed { i, p ->
            FilterChip(i == theme, { vm.set("theme", i.toString()) }, { Text(p.name) },
                leadingIcon = { Box(Modifier.size(15.dp).background(p.primary, androidx.compose.foundation.shape.CircleShape)) })
        }
    }
    Caption("纸张")
    ChipStrip(listOf("默认", "暖黄", "青绿"), vm.data.settings["paper"]?.toIntOrNull() ?: 0) { vm.set("paper", it.toString()) }
    var editing by remember { mutableStateOf(false) }
    TextButton(onClick = { editing = true }) { Text("自定义栏目提示") }
    if (editing) {
        var hints by remember { mutableStateOf(sections.indices.map { vm.data.settings["hint$it"].orEmpty() }) }
        Ask("留空使用默认提示", { editing = false }, {
            val edits = hints
            vm.runJob({ editing = false }) { transaction { edits.forEachIndexed { i, s -> set("hint$i", s.trim()) } } }
        }) {
            displayOrder.forEach { i -> Input(hints[i], sections[i]) { hints = hints.changed(i, it) } }
            TextButton(onClick = { hints = List(sections.size) { "" } }) { Text("恢复默认提示") }
        }
    }
}

@Composable fun MarkdownNote(body: String) {
    val accent = MaterialTheme.colorScheme.primary
    val tint = MaterialTheme.colorScheme.secondaryContainer
    val note = remember(body, accent, tint) {
        buildAnnotatedString {
            val tokens = Regex("""(\*\*[^*]+\*\*|`[^`]+`)""")
            var fenced = false
            body.lines().forEachIndexed { i, raw ->
                if (i != 0) append("\n")
                if (raw.startsWith("```")) { fenced = !fenced; return@forEachIndexed }
                if (fenced) {
                    withStyle(SpanStyle(fontFamily = FontFamily.Monospace, background = tint)) { append(raw) }
                    return@forEachIndexed
                }
                val level = raw.takeWhile { it == '#' }.length
                val heading = level in 1..6 && raw.getOrNull(level) == ' '
                val line = when {
                    heading -> raw.drop(level + 1)
                    raw.startsWith("> ") -> "┃ " + raw.drop(2)
                    Task.parse(raw) != null -> (if (Task.parse(raw)?.state == "x") "☑ " else "☐ ") + raw.trim().drop(6)
                    raw.startsWith("- ") -> "• " + raw.drop(2)
                    else -> raw
                }
                val span = if (heading) SpanStyle(color = accent, fontWeight = FontWeight.Bold, fontSize = (27 - level * 2).sp) else SpanStyle()
                withStyle(span) {
                    var offset = 0
                    for (token in tokens.findAll(line)) {
                        append(line.substring(offset, token.range.first))
                        val bold = token.value.startsWith("**")
                        val trim = if (bold) 2 else 1
                        withStyle(if (bold) SpanStyle(fontWeight = FontWeight.Bold) else SpanStyle(background = tint, fontFamily = FontFamily.Monospace)) {
                            append(token.value.drop(trim).dropLast(trim))
                        }
                        offset = token.range.last + 1
                    }
                    append(line.substring(offset))
                }
            }
        }
    }
    Text(note, lineHeight = 30.sp)
}
