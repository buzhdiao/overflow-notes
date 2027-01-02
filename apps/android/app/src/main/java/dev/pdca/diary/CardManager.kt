package dev.pdca.diary

import android.app.DatePickerDialog
import android.content.ClipData
import android.content.ClipboardManager
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.gestures.detectDragGesturesAfterLongPress
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInParent
import androidx.compose.ui.zIndex
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import java.time.LocalDate

@Composable private fun CardActions(content: @Composable RowScope.() -> Unit) {
    Row(Modifier.horizontalScroll(rememberScrollState()), verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp), content = content)
}

@Composable private fun Choice(title: String, options: Map<String, String>, value: String, select: (String) -> Unit) {
    Caption(title)
    ChipStrip(options.values.toList(), options.keys.indexOf(value)) { select(options.keys.elementAt(it)) }
}

@Composable private fun Flag(title: String, value: Boolean, toggle: (Boolean) -> Unit) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(title, Modifier.weight(1f))
        Switch(checked = value, onCheckedChange = toggle)
    }
}

private fun CardSpec.scheduleLabel(): String = if (days.isEmpty()) "每天"
    else "周" + days.map { "一二三四五六日"[it - '1'] }.joinToString("、")

@Composable private fun EditSpec(original: CardSpec, creating: Boolean, groups: List<String>,
                                close: () -> Unit, accept: (CardSpec) -> Unit) {
    var item by remember { mutableStateOf(original) }
    var error by remember { mutableStateOf("") }
    Ask(if (creating) "新建卡片" else "编辑卡片", close, {
        val result = item.copy(title = item.title.trim(), group = item.group.trim())
        if (result.title.isEmpty() || result.title.length > 60) error = "请填写 1 到 60 字的名称"
        else if (runCatching {
            val test = CardTemplate("preview", "预览", 1, listOf(result))
            val values = if (result.builtin == null) mapOf(result.id to result.seed) else emptyMap()
            CardSnapshot(test, values).encode()
        }.isFailure) error = "初始值格式不正确或内容过长"
        else accept(result)
    }) {
        Input(item.title, "卡片名称") { item = item.copy(title = it.take(60)) }
        if (error.isNotEmpty()) Text(error, color = MaterialTheme.colorScheme.error)
        if (creating) Choice("类型", cardKinds, item.kind) {
            item = item.copy(kind = it, unit = "", stats = false, seed = "", carry = "")
        } else Caption(item.builtin?.let { "原栏目 · " + sections[it] } ?: "类型 · " + cardKinds[item.kind])
        Input(item.icon, "图标或表情") { item = item.copy(icon = it) }
        Input(item.group, "组合名称，留空则独立显示") { item = item.copy(group = it) }
        if (groups.isNotEmpty()) ChipStrip(groups, groups.indexOf(item.group)) { item = item.copy(group = groups[it]) }
        Input(item.hint, "书写提示") { item = item.copy(hint = it) }
        if (item.kind in numericKinds) {
            Input(item.unit, "单位") { item = item.copy(unit = it) }
        }
        if (item.kind in numericKinds || item.kind in listOf("check", "mood")) {
            Flag("纳入统计", item.stats) { item = item.copy(stats = it) }
        }
        val seedLabel = when (item.kind) {
            "habit" -> "初始值，0 或 1"
            "progress", "rating" -> "初始值，0 到 100"
            "time" -> "初始时间，如 09:00"
            else -> "初始内容（不填写个人记录）"
        }
        OutlinedTextField(item.seed, { item = item.copy(seed = it) }, Modifier.fillMaxWidth(), label = { Text(seedLabel) })
        Choice("昨日同卡", buildMap {
            put("", "不继承"); put("copy", "复制")
            if (item.kind in setOf("check", "text")) put("unfinished", "仅未完成")
            put("reference", "只参考")
        }, item.carry) { item = item.copy(carry = it) }
        if (item.builtin == 0) Caption("已有的昨日改进与延期任务优先保留。")
        Choice("底色", linkedMapOf("default" to "默认", "blue" to "蓝", "green" to "绿",
            "orange" to "橙", "purple" to "紫"), item.color) { item = item.copy(color = it) }
        Choice("书写高度", linkedMapOf("normal" to "标准", "compact" to "紧凑", "tall" to "加高"),
            item.height) { item = item.copy(height = it) }
        Caption("每周显示 · " + item.scheduleLabel())
        CardActions {
            FilterChip(item.days.isEmpty(), { item = item.copy(days = "") }, { Text("每天") })
            "一二三四五六日".forEachIndexed { i, name ->
                FilterChip((i + 1).digitToChar() in item.days, { item = item.toggleDay(i + 1) }, { Text("周$name") })
            }
        }
        Caption("自动套用时，其他日期暂时隐藏，可从当日日记恢复。")
        Flag("默认折叠", item.collapsed) { item = item.copy(collapsed = it) }
        Flag("隐藏卡片", item.hidden) { item = item.copy(hidden = it) }
    }
}

@Composable private fun DesignCards(draft: CardTemplate, library: CardLibrary, change: (CardTemplate) -> Unit) {
    var editing by remember { mutableStateOf<CardSpec?>(null) }
    var reuse by remember { mutableStateOf(false) }
    val groups = draft.items.map { it.group }.filter { it.isNotBlank() }.distinct()
    val available = displayOrder.map(::builtInCard).filter { candidate -> draft.items.none { it.id == candidate.id } }
    Input(draft.name, "模板名称") { change(draft.copy(name = it.take(60))) }
    CardActions {
        FilledTonalButton(onClick = { editing = CardSpec("c-" + id(), "") }, enabled = draft.items.size < 64) {
            Text("＋ 自定义卡片")
        }
        OutlinedButton(onClick = { reuse = true }, enabled = draft.items.size < 64) { Text("添加栏目或组合") }
    }
    Caption("长按卡片标题上下拖动排序。同名组合可一起移动和复用。移除只修改布局，应用时原有文字和图片仍会保留。")
    if (reuse) Ask("添加栏目或组合", { reuse = false }, { reuse = false }) {
        if (available.isNotEmpty()) Caption("内置栏目")
        available.forEach { item ->
            TextButton(onClick = { change(draft.addGroup(listOf(item))); reuse = false }) { Text(item.title) }
        }
        Caption("从模板复用组合 · 跳过已有卡片")
        for (template in library.choices) {
            val grouped = template.items.filter { it.group.isNotBlank() }.groupBy { it.group }
            for ((name, items) in grouped) {
                val count = items.count { item -> draft.items.none { it.id == item.id } }
                TextButton(onClick = { change(draft.addGroup(items)); reuse = false },
                    enabled = count > 0 && draft.items.size + count <= 64) {
                    Text("${template.name} · $name  +$count")
                }
            }
        }
    }
    editing?.let { selected ->
        val index = draft.items.indexOfFirst { it.id == selected.id }
        EditSpec(selected, index < 0, groups, { editing = null }) { updated ->
            change(if (index < 0) draft.addGroup(listOf(updated)) else draft.copy(items = draft.items.changed(index, updated)))
            editing = null
        }
    }
    val centers = remember { mutableMapOf<String, Float>() }
    draft.items.forEachIndexed { index, item ->
        if (item.group.isNotBlank() && draft.items.indexOfFirst { it.group == item.group } == index) {
            CardActions {
                Heading(item.group)
                TextButton(onClick = { change(draft.move(index, -1, true)) }) { Text("组合上移") }
                TextButton(onClick = { change(draft.move(index, 1, true)) }) { Text("组合下移") }
            }
        }
        key(item.id) {
            var drag by remember { mutableFloatStateOf(0f) }
            Box(Modifier.fillMaxWidth().zIndex(if (drag != 0f) 1f else 0f).onGloballyPositioned {
                centers[item.id] = it.positionInParent().y + it.size.height / 2f
            }) {
                Box(Modifier.graphicsLayer {
                    translationY = drag
                    alpha = if (drag != 0f) 0.9f else 1f
                }) {
                    CardSurface(item) {
                        Text("☰   ${index + 1}. ${item.label}",
                            Modifier.fillMaxWidth().pointerInput(draft, index) {
                                detectDragGesturesAfterLongPress(
                                    onDragCancel = { drag = 0f },
                                    onDragEnd = {
                                        val moved = draft.drop(index, drag, centers)
                                        drag = 0f
                                        if (moved != draft) change(moved)
                                    }
                                ) { event, delta ->
                                    event.consume()
                                    drag += delta.y
                                }
                            }.padding(vertical = 12.dp))
                        Caption(listOfNotNull(item.group.takeIf { it.isNotEmpty() }, cardKinds[item.kind], item.scheduleLabel(),
                            "折叠".takeIf { item.collapsed }, "隐藏".takeIf { item.hidden }).joinToString(" · "))
                        CardActions {
                            TextButton(onClick = { editing = item }) { Text("编辑") }
                            TextButton(onClick = { change(draft.move(index, -1)) }, enabled = index > 0) { Text("上移") }
                            TextButton(onClick = { change(draft.move(index, 1)) }, enabled = index < draft.items.lastIndex) { Text("下移") }
                            TextButton(onClick = { change(draft.copy(items = draft.items.changed(index, item.copy(hidden = !item.hidden)))) }) {
                                Text(if (item.hidden) "显示" else "隐藏")
                            }
                            TextButton(onClick = { change(draft.copy(items = draft.items - item)) }) { Text("移除") }
                        }
                    }
                }
            }
        }
    }
}

@Composable private fun RuleEditor(library: CardLibrary, date: LocalDate, save: (CardLibrary) -> Unit) {
    var rules by remember(library) { mutableStateOf(library) }
    var chosen by remember { mutableStateOf(date) }
    val context = LocalContext.current
    val choices = mapOf("" to "沿用") + library.choices.associate { it.id to it.name }
    Caption("空白日记首次编辑时按指定日期、月末、周末或工作日、默认的顺序选择。既有日记不会随规则更新。")
    Choice("默认 · 沿用标准 PDCA", choices, rules.defaultId) { rules = rules.copy(defaultId = it) }
    Choice("周一至周五", choices, rules.weekday) { rules = rules.copy(weekday = it) }
    Choice("周六、周日", choices, rules.weekend) { rules = rules.copy(weekend = it) }
    Choice("每月最后一天", choices, rules.monthEnd) { rules = rules.copy(monthEnd = it) }
    OutlinedButton(onClick = {
        DatePickerDialog(context, { _, y, m, d -> chosen = LocalDate.of(y, m + 1, d) },
            chosen.year, chosen.monthValue - 1, chosen.dayOfMonth).show()
    }) { Text("指定日期 · $chosen") }
    Choice("当日模板", choices, rules.dates[chosen].orEmpty()) {
        rules = rules.copy(dates = if (it.isBlank()) rules.dates - chosen else rules.dates + (chosen to it))
    }
    Caption("预计采用 · " + rules.select(chosen).name)
    for ((day, name) in rules.dates.toSortedMap()) {
        TextButton(onClick = { chosen = day }) { Text("$day · " + choices[name]) }
    }
    Button(onClick = { save(rules) }) { Text("保存规则") }
}

@Composable fun CardManager(vm: DiaryModel, close: () -> Unit) = CardManager(vm, close, null)

@Composable internal fun CardManager(vm: DiaryModel, close: () -> Unit, applied: ((Day) -> Unit)?) {
    val raw = vm.data.settings["cardLibrary"].orEmpty()
    val libraries = remember(raw) { runCatching { CardLibrary.parse(raw) } }
    val library = libraries.getOrDefault(CardLibrary())
    val current = vm.entry
    val yesterday = vm.data.days[current.date.minusDays(1)]
    val today = remember(current, library) {
        if (current.canBindCards()) library.select(current.date) else CardSnapshot.parse(current.cards).template
    }
    var tab by remember { mutableIntStateOf(0) }
    var draft by remember { mutableStateOf(today) }
    var undo by remember { mutableStateOf<CardTemplate?>(null) }
    var message by remember { mutableStateOf("") }
    var exchange by remember { mutableStateOf("") }
    var delete by remember { mutableStateOf<CardTemplate?>(null) }
    var confirm by remember { mutableStateOf(false) }
    val clipboard = LocalContext.current.getSystemService(ClipboardManager::class.java)
    fun choose(value: CardTemplate, page: Int) {
        undo = draft
        draft = value
        tab = page
        message = ""
    }
    fun persist(value: CardLibrary, done: () -> Unit) {
        if (vm.busy || vm.dirty) { message = "日记保存中，请稍后再试"; return }
        if (libraries.isFailure) { message = "模板库读取失败，已保留原数据"; return }
        val content = value.encode()
        vm.runJob({ done(); message = "已保存到本机" }) { set("cardLibrary", content) }
    }
    fun save() {
        val result = runCatching { library.save(draft.copy(name = draft.name.trim())) }
        result.onSuccess { next -> persist(next) { draft = next.templates.last(); tab = 0 } }
            .onFailure { message = "请填写模板名称并检查卡片设置和初始值" }
    }
    if (confirm) Ask("应用到 ${current.date}？", { confirm = false }, {
        confirm = false
        runCatching {
            CardTemplate.importDefinition(draft.obj().toString())
            current.applyCards(draft, yesterday)
        }.onSuccess {
            if (!vm.busy && !vm.locked) {
                if (applied == null) vm.change(it, true) else applied(it)
                close()
            }
        }.onFailure { message = "应用失败，请检查卡片类型、初始值及保留内容后的数量限制" }
    }) {
        Text("这一天将使用「${draft.name}」。手动应用忽略每周显示规则。原有内容不会被清空，未采用的卡片可从隐藏区恢复。")
    }
    delete?.let { old ->
        Ask("移除「${old.name}」？", { delete = null }, {
            delete = null
            persist(library.remove(old.id)) { if (draft.id == old.id) draft = cardPresets.first() }
        }) { Text("同时移除引用该模板的规则。已写日记保留当时的版本。") }
    }
    Dialog(onDismissRequest = close, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(color = MaterialTheme.colorScheme.background) {
            Column(Modifier.fillMaxSize().systemBarsPadding().imePadding().padding(14.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.weight(1f)) { Heading("卡片与模板") }
                    if (undo != null) TextButton(onClick = { draft = undo!!; undo = null }) { Text("撤销") }
                    TextButton(onClick = close) { Text("关闭") }
                }
                ChipStrip(listOf("模板库", "编辑", "预览", "规则", "交换"), tab) { tab = it; message = "" }
                if (message.isNotEmpty()) Text(message, color = MaterialTheme.colorScheme.primary)
                if (libraries.isFailure) Caption("本机模板库读取失败，暂时无法覆盖保存。")
                if (vm.busy) LinearProgressIndicator(Modifier.fillMaxWidth())
                key(tab) {
                    Column(Modifier.weight(1f).verticalScroll(rememberScrollState()),
                        verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        when (tab) {
                            0 -> {
                                Caption("选择模板查看布局。内置模板编辑后另存，修改模板不会改写已记录的日期。")
                                CardActions {
                                    FilledTonalButton(onClick = { choose(today, 1) }) { Text("编辑当日布局") }
                                    OutlinedButton(onClick = { choose(CardTemplate(id(), "", 1, emptyList()), 1) }) {
                                        Text("新建模板")
                                    }
                                }
                                for (template in library.choices.sortedBy { it in cardPresets }) {
                                    CardBlock {
                                        Heading(template.name + " · v" + template.version)
                                        Caption(template.items.filterNot { it.hidden }.joinToString(" · ") { it.label })
                                        CardActions {
                                            TextButton(onClick = { choose(template, 2) }) { Text("预览") }
                                            TextButton(onClick = { choose(template, 1) }) { Text("编辑") }
                                            TextButton(onClick = { choose(template.duplicate(), 1) }) { Text("复制") }
                                            if (template in library.templates) {
                                                TextButton(onClick = { delete = template }) { Text("删除") }
                                            }
                                        }
                                    }
                                }
                            }
                            1 -> DesignCards(draft, library) { choose(it, 1) }
                            2 -> {
                                Heading(draft.name)
                                Caption("仅预览布局和预填内容，评分及私密入口仍在顶部。")
                                draft.items.filterNot { it.hidden }.forEach { item ->
                                    CardSurface(item) {
                                        Heading(item.label)
                                        Caption(listOf(item.group, cardKinds[item.kind].orEmpty(), item.unit, item.scheduleLabel())
                                            .filter { it.isNotBlank() }.joinToString(" · "))
                                        if (!item.collapsed) Text(item.seed.ifBlank { item.hint })
                                    }
                                }
                                Caption("隐藏 ${draft.items.count { it.hidden }} 张")
                            }
                            3 -> RuleEditor(library, current.date) { persist(it) {} }
                            else -> {
                                Caption("仅交换单个模板的定义，含初始内容，不含日记值。请勿在初始内容中填写私密信息。")
                                OutlinedButton(onClick = {
                                    runCatching { CardTemplate.importDefinition(draft.obj().toString()) }
                                        .onSuccess {
                                            if (clipboard == null) {
                                                message = "系统剪贴板不可用"
                                                return@onSuccess
                                            }
                                            clipboard.setPrimaryClip(ClipData.newPlainText("日记模板", draft.obj().toString()))
                                            message = "已复制「${draft.name}」模板定义"
                                        }.onFailure { message = "请先完善模板" }
                                }) { Text("复制「${draft.name}」JSON") }
                                OutlinedTextField(exchange, { exchange = it }, Modifier.fillMaxWidth(),
                                    minLines = 4, maxLines = 10, label = { Text("粘贴模板 JSON") })
                                Button(onClick = {
                                    runCatching { CardTemplate.importDefinition(exchange) }.onSuccess { imported ->
                                        choose(if (library.choices.any { it.id == imported.id }) imported.duplicate() else imported, 2)
                                        message = "已导入预览，确认后保存到模板库"
                                    }.onFailure { message = "模板格式无效或包含日记值" }
                                }) { Text("导入预览") }
                            }
                        }
                    }
                }
                if (tab == 1 || tab == 2) CardActions {
                    Button(onClick = ::save, enabled = !vm.busy) { Text("保存模板") }
                    OutlinedButton(onClick = { confirm = true }, enabled = !vm.busy) { Text("应用到当日") }
                    TextButton(onClick = { choose(draft.duplicate(), 1) }) { Text("另存副本") }
                }
            }
        }
    }
}
