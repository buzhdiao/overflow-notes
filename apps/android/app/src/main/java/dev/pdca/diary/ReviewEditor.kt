package dev.pdca.diary

import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier

@Composable internal fun ReviewTemplateDialog(vm: DiaryModel, kind: String, layout: ReviewLayout,
                                             sources: Map<String, String>, close: () -> Unit) {
    var draft by remember { mutableStateOf(layout) }
    var error by remember { mutableStateOf("") }
    val name = reviewKinds.getValue(kind)
    val library = vm.data.settings["cardLibrary"].orEmpty()
    val available = remember(library, sources) {
        val templates = runCatching { CardLibrary.parse(library).choices }.getOrDefault(emptyList())
        // A new quarter may have no entries yet. Allow choosing a card from the local template library.
        buildMap {
            putAll(sources)
            for (template in templates) {
                for (item in template.items) {
                    if (item.builtin == null) putIfAbsent(item.id, item.title)
                }
            }
        }
    }
    Ask("${name}复盘模板", close, {
        val encoded = runCatching { draft.encode() }.getOrNull()
        if (encoded == null) error = "请为四个栏目填写名称"
        else if (!vm.busy) {
            vm.runJob({ close(); vm.say("${name}复盘模板已保存") }) { set("reviewLayout-$kind", encoded) }
        }
    }) {
        Caption("仅调整本机所有${name}复盘的布局，不改写复盘内容。")
        if (error.isNotEmpty()) Text(error, color = MaterialTheme.colorScheme.error)
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("默认显示趋势", Modifier.weight(1f))
            Switch(draft.chart, { draft = draft.copy(chart = it) })
        }
        Caption("默认摘录")
        val choices = if (draft.source in available) available else available + (draft.source to "此前选定的卡片")
        ChipStrip(choices.values.toList(), choices.keys.indexOf(draft.source)) {
            draft = draft.copy(source = choices.keys.elementAt(it))
        }
        draft.slots.forEachIndexed { i, slot ->
            key(slot.index) {
                HorizontalDivider()
                Heading(sections[slot.index])
                fun update(next: ReviewSlot) { draft = draft.copy(slots = draft.slots.changed(i, next)) }
                Input(slot.title, "栏目名称") { update(slot.copy(title = it.take(60))) }
                Input(slot.hint, "书写提示") { update(slot.copy(hint = it.take(500))) }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    TextButton(onClick = { draft = draft.move(i, -1) }, enabled = i > 0) { Text("上移") }
                    TextButton(onClick = { draft = draft.move(i, 1) }, enabled = i < 3) { Text("下移") }
                    Checkbox(slot.collapsed, { update(slot.copy(collapsed = it)) })
                    Text("折叠")
                }
            }
        }
        TextButton(onClick = { draft = ReviewLayout(); error = "" }) { Text("恢复标准布局") }
    }
}

@Composable internal fun ReviewExcerpts(vm: DiaryModel, days: List<Day>, layout: ReviewLayout,
                                        sources: Map<String, String>) {
    var selected by remember(layout) { mutableStateOf(layout.source) }
    val choices = if (selected in sources) sources else sources + (selected to "此前选定的卡片")
    Caption("本期摘录")
    ChipStrip(choices.values.toList(), choices.keys.indexOf(selected)) { selected = choices.keys.elementAt(it) }
    if (selected.isNotEmpty()) {
        val excerpts = remember(days, selected) { reviewExcerpts(days, selected) }
        if (excerpts.isEmpty()) Caption("本期暂无记录")
        var limit by remember(selected) { mutableIntStateOf(10) }
        excerpts.take(limit).forEach { excerpt ->
            key(excerpt.date, selected) {
                CardBlock {
                    TextButton(onClick = { vm.go(Page.Diary, excerpt.date) }) {
                        Text("${excerpt.date} · ${excerpt.title}")
                    }
                    if (excerpt.text.isNotBlank()) Text(excerpt.text)
                    excerpt.photos.forEach { name -> Photo(vm, name, excerpt.photos) }
                }
            }
        }
        if (excerpts.size > limit) {
            TextButton(onClick = { limit += 10 }) { Text("加载更多 · 剩余 ${excerpts.size - limit} 条") }
        }
    }
}
