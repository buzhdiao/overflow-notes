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

import android.Manifest
import android.content.Intent
import android.net.Uri
import androidx.core.net.toUri
import android.os.Build
import android.speech.RecognizerIntent
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts.*
import java.io.File

class Transfer(val action: String, val password: String, val prefix: String, val skip: Boolean, val fill: MergeOptions, val options: ZipOptions = ZipOptions())
class Actions(val photo: (PickVisualMediaRequest) -> Unit, val voice: (Intent) -> Unit,
              val document: (Transfer) -> Unit, val permission: (String) -> Unit)
val LocalActions = staticCompositionLocalOf<Actions> { error("缺少系统入口") }

@Composable fun actions(vm: DiaryModel): Actions {
    LaunchedEffect(vm.pending, vm.foreground, vm.locked, vm.ready, vm.busy) {
        if (vm.foreground && vm.ready && !vm.locked && !vm.busy) {
            val callback = vm.pending
            vm.pending = null
            callback?.invoke()
        }
    }
    val mic = rememberLauncherForActivityResult(StartActivityForResult()) { result ->
        val text = result.data?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)?.firstOrNull()
        val i = vm.inputSection
        val card = vm.inputCard
        vm.inputCard = ""
        vm.inputSection = -1
        if (result.resultCode != android.app.Activity.RESULT_OK || text == null) return@rememberLauncherForActivityResult
        if (card.isNotEmpty()) vm.pending = {
            if (vm.date == vm.inputDay) runCatching {
                val d = bindCards(vm.entry, vm.entry, vm.data.settings["cardLibrary"].orEmpty(),
                    vm.data.days[vm.date.minusDays(1)])
                vm.change(appendCardVoice(d, card, text))
            }.onFailure { vm.say("无法写入语音，请确认卡片和内容长度") }
        } else if (i in sections.indices) vm.pending = {
            if (vm.date == vm.inputDay) vm.change(vm.entry.edit(i, listOf(vm.entry.fields[i], text).filter(String::isNotBlank).joinToString("\n")))
        }
    }
    val picker = rememberLauncherForActivityResult(PickVisualMedia()) { uri ->
        val i = vm.inputSection
        val card = vm.inputCard
        vm.inputCard = ""
        vm.inputSection = -1
        if (uri != null && i in sections.indices) vm.pending = { vm.importPhoto(uri, i, vm.inputDay, card) }
    }
    fun receive(uri: Uri?) {
        val r = vm.request
        vm.request = null
        if (r != null && uri != null) vm.pending = { vm.transfer(uri, null, r.action, r.password, r.prefix, r.skip, r.fill, options = r.options) }
    }
    val zip = rememberLauncherForActivityResult(CreateDocument("application/zip"), ::receive)
    val backup = rememberLauncherForActivityResult(CreateDocument("application/octet-stream"), ::receive)
    val open = rememberLauncherForActivityResult(OpenDocument(), ::receive)
    val location = rememberLauncherForActivityResult(RequestPermission()) { granted ->
        if (granted) vm.pending = { vm.runJob({ vm.weatherNow() }) { set("weather", "1") } }
        else vm.say("可继续手动填写天气")
    }
    val notice = rememberLauncherForActivityResult(RequestPermission()) { granted ->
        if (granted) vm.pending = { vm.set("remind", "1") }
    }
    return Actions({ picker.launch(it) }, { mic.launch(it) }, { r ->
        vm.request = r
        val name = "PDCA-${r.prefix.ifEmpty { LocalDate.now().toString() }}"
        runCatching {
            when (r.action) {
                "zip" -> zip.launch("$name.zip")
                "backup" -> backup.launch("$name.pdca")
                else -> open.launch(arrayOf("*/*"))
            }
        }.onFailure { vm.request = null; vm.say("无法打开系统文件选择器") }
    }, { if (it == "weather") location.launch(Manifest.permission.ACCESS_COARSE_LOCATION)
        else if (Build.VERSION.SDK_INT >= 33) notice.launch(Manifest.permission.POST_NOTIFICATIONS)
        else vm.set("remind", "1") })
}

@Composable private fun Choice(text: String, value: Boolean, update: (Boolean) -> Unit) {
    Row(verticalAlignment = androidx.compose.ui.Alignment.CenterVertically) {
        Text(text, Modifier.weight(1f))
        Switch(value, update)
    }
}

@Composable fun Settings(vm: DiaryModel) {
    val ctx = LocalContext.current
    val actions = LocalActions.current
    val options = vm.data.settings
    var cards by remember { mutableStateOf(false) }
    if (cards) CardManager(vm) { cards = false }
    var gate by remember { mutableStateOf(false) }
    if (gate) {
        BackHandler { gate = false }
        Gate(vm, "app", "修改应用密码", vm.appLock, true) {
            it.fill(0)
            gate = false
            vm.say("应用密码已修改")
        }
        return
    }
    Sheet {
        CardBlock {
            Heading("数据与隐私")
            var clean by remember { mutableStateOf(false) }
            TextButton(onClick = { vm.runJob { vm.say(checkStorage()) } }) { Text("检查数据库和图片分块") }
            TextButton(onClick = { clean = true }) { Text("清理未引用原图") }
            if (clean) Ask("永久清理未引用原图？", { clean = false }, {
                clean = false
                vm.runJob { cleanMedia(); vm.say("清理完成") }
            }) { Text("保留日记、历史和回收站仍在使用的图片。") }
            Button(onClick = { vm.go(Page.Archive) }) { Text("导出、备份与恢复") }
            TextButton(onClick = { gate = true }) { Text("修改应用密码") }
            Caption("应用闲置后返回首页")
            Options(vm, "appIdle", "0", listOf("1","5","15","30","0"), listOf("1 分钟","5 分钟","15 分钟","30 分钟","关闭"))
            Caption("加密笔记本离开应用时锁定，闲置时限可调整。")
            Options(vm, "idle", "5", listOf("1","5","15","30","0"), listOf("1 分钟","5 分钟","15 分钟","30 分钟","关闭"))
        }
        CardBlock {
            Heading("外观与书写")
            Button(onClick = { cards = true }) { Text("卡片与模板") }
            StyleSettings(vm)
            Options(vm, "dark", "", listOf("","0","1"), listOf("跟随系统","浅色","深色"))
            Caption("正文字号")
            Options(vm, "font", "17", listOf("14","16","17","18","20","22","24","28"))
            Caption("行距")
            Options(vm, "spacing", "1.55", listOf("1.25","1.55","1.8","2.0"))
            Choice("粗体", options["bold"] == "1") { vm.set("bold", if (it) "1" else "0") }
            Choice("写作提示", options["hints"] != "0") { vm.set("hints", if (it) "1" else "0") }
            Writing(vm, "今天，我想记下一件小事。", "") {}
        }
        CardBlock {
            Heading("每日自动记录")
            Caption("计划在当地凌晨 1 点执行，系统省电策略可能延迟。开启天气后会将大致经纬度发送至 Open-Meteo 查询，位置和天气存入本机加密库。可在日记中手动修正。")
            Choice("自动记录天气", options["weather"] == "1") {
                if (it) actions.permission("weather") else vm.set("weather", "0")
            }
            if (options["weather"] == "1") {
                Caption("如需后台定位，请在系统权限中将位置设为始终允许。")
                TextButton(onClick = { ctx.startActivity(Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    "package:${ctx.packageName}".toUri())) }) { Text("打开系统设置") }
            }
            Choice("每日生成后提醒", options["remind"] == "1") {
                if (it) actions.permission("remind") else vm.set("remind", "0")
            }
        }
    }
}

@Composable private fun Options(vm: DiaryModel, key: String, fallback: String, values: List<String>, labels: List<String> = values) {
    Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        values.forEachIndexed { i, v ->
            FilterChip(vm.data.settings[key].orEmpty().ifEmpty { fallback } == v, { vm.set(key, v) }, { Text(labels[i]) })
        }
    }
}

@Composable fun ArchivePage(vm: DiaryModel) {
    var action by remember { mutableStateOf("") }
    var local by remember { mutableStateOf<File?>(null) }
    var prefix by remember { mutableStateOf("") }
    val actions = LocalActions.current
    var export by remember { mutableStateOf<Transfer?>(null) }
    var options by remember { mutableStateOf(ZipOptions()) }
    var customize by remember { mutableStateOf(false) }
    export?.let { request ->
        BackHandler { export = null }
        Gate(vm, "app", "导出前验证应用密码", vm.appLock, false) {
            it.fill(0)
            export = null
            actions.document(request)
        }
        return
    }
    Sheet {
        CardBlock {
            Heading("导出日记本")
            Caption("ZIP 含普通日记、天气和图片，可直接阅读。请妥善保管明文文件。")
            Row {
                listOf("", vm.date.toString().take(7), vm.date.toString()).forEach {
                    FilterChip(prefix == it, { prefix = it }, { Text(it.ifEmpty { "全部" }) })
                }
            }
            TextButton(onClick = { customize = !customize }) {
                Text(if (customize) "收起导出选项" else if (options == ZipOptions()) "选择导出内容" else "已自定义导出内容")
            }
            if (customize) ZipChoices(options) { options = it }
            Button(onClick = { action = "zip" }) { Text("导出 ZIP") }
        }
        CardBlock {
            Heading("迁移与恢复")
            Caption("加密备份包含日记、照片、复盘、笔记本及隐私日记。独立密码继续有效。历史、回收站及设备设置留在本机。")
            Button(onClick = { action = "backup" }) { Text("创建加密备份") }
            TextButton(onClick = { action = "fromBackup" }) { Text("恢复 .pdca 备份") }
            TextButton(onClick = { action = "fromZip" }) { Text("导入本应用的 ZIP") }
        }
        CardBlock {
            Heading("本机备份")
            if (vm.backupStatus.isNotEmpty()) Caption(vm.backupStatus)
            vm.data.files.firstOrNull()?.let { Caption("最近备份  " + java.text.DateFormat.getDateTimeInstance().format(java.util.Date(it.lastModified()))) }
            Caption("按天保留最近 7 份。卸载时会清除，换机请先创建加密备份。")
            Choice("自动备份", vm.data.settings["auto"] == "1") { vm.set("auto", if (it) "1" else "0") }
            Choice("额外保留最近 4 周和 12 个月的备份", vm.data.settings["extended"] == "1") {
                vm.set("extended", if (it) "1" else "0")
            }
            Caption("恢复前另存加密快照，最多两份。关闭长期保留后不再新增周、月备份。")
            Button(onClick = { vm.runJob { localBackup(vm.app, true) } }) { Text("立即备份到本机") }
            vm.data.files.forEach { file ->
                TextButton(onClick = { local = file; action = "local" }) { Text("恢复 ${backupLabel(file)}") }
            }
        }
    }
    vm.preview?.let { p ->
        Ask("确认导入预览", { vm.preview = null }, { vm.preview = null; p.confirm() }) {
            Text(p.summary)
            Caption("确认后写入本机，取消将保留原数据。")
        }
    }
    if (action.isNotEmpty()) {
        var password by remember { mutableStateOf("") }
        var again by remember { mutableStateOf("") }
        var skip by remember { mutableStateOf(false) }
        var fill by remember { mutableStateOf(MergeOptions()) }
        val restore = action !in listOf("backup","zip")
        fun close() { action = ""; local = null }
        Ask(if (restore) "预览合并结果" else "确认导出", { close() }, {
            if (action == "backup" && (password.length < 8 || password != again)) vm.say("请输入相同的密码，至少 8 位")
            else if (restore && fill.startDay != null && fill.endDay != null && fill.startDay!! > fill.endDay!!)
                vm.say("结束日期不能早于开始日期")
            else if (restore && !fill.diaries && !fill.privateDiary && !fill.reviews && !fill.notebooks)
                vm.say("请至少选择一种恢复内容")
            else if (action == "fromBackup" && password.isEmpty()) vm.say("请输入备份密码")
            else {
                if (local != null) vm.transfer(null, local, action, "", "", skip, fill)
                else {
                    val request = Transfer(action, password, if (action == "zip") prefix else "", skip, fill, options)
                    if (restore) actions.document(request) else export = request
                }
                close()
            }
        }) {
            if (action == "zip") Text("即将导出未加密的日记压缩包。")
            if (action == "backup" || action == "fromBackup") Password(password, "备份密码") { password = it }
            if (action == "backup") Password(again, "再次输入密码") { again = it }
            if (restore) {
                Caption("默认保留已有内容。合并前会在本机创建独立的加密快照。")
                RestoreChoices(fill, action == "fromZip") { fill = it }
                if (action != "fromZip") Choice("跳过密码冲突的加密区", skip) { skip = it }
            }
        }
    }
}

@Composable private fun ZipChoices(o: ZipOptions, change: (ZipOptions) -> Unit) {
    Caption("仅影响本次 ZIP。原图可能自带拍摄位置，隐藏位置时建议同时关闭原图。")
    Choice("图片", o.photos) { change(o.copy(photos = it)) }
    if (o.photos) {
        Choice("清除 JPEG 的 EXIF 和注释", o.stripExif) { change(o.copy(stripExif = it)) }
        if (o.stripExif) Caption("仅支持 JPEG，其他格式将停止导出。去除方向信息可能影响图片显示。")
    }
    Choice("天气", o.weather) { change(o.copy(weather = it)) }
    if (o.weather) Choice("地点与坐标", o.location) { change(o.copy(location = it)) }
    Choice("标签", o.tags) { change(o.copy(tags = it)) }
    Choice("收藏", o.favorite) { change(o.copy(favorite = it)) }
    Choice("心情", o.mood) { change(o.copy(mood = it)) }
    Choice("每日评分", o.score) { change(o.copy(score = it)) }
    Choice("模板和自定义卡片（含隐藏项）", o.cards) { change(o.copy(cards = it)) }
    Caption("内置栏目 · 排除改进时也会排除自动继承的计划")
    for (i in displayOrder) Choice(sections[i], o.sections[i]) {
        change(o.copy(sections = o.sections.changed(i, it)))
    }
    TextButton(onClick = { change(ZipOptions()) }) { Text("恢复全部") }
}

@Composable private fun RestoreChoices(fill: MergeOptions, zip: Boolean, change: (MergeOptions) -> Unit) {
    val ctx = LocalContext.current
    if (!zip) {
        Choice("普通日记、天气和图片", fill.diaries) { change(fill.copy(diaries = it)) }
        Choice("隐私日记", fill.privateDiary) { change(fill.copy(privateDiary = it)) }
    }
    if (fill.diaries || fill.privateDiary) {
        Caption("日记日期范围（不限制复盘和笔记）")
        Row(Modifier.horizontalScroll(rememberScrollState())) {
            TextButton(onClick = { pickDate(ctx, fill.startDay ?: LocalDate.now()) { change(fill.copy(startDay = it)) } }) {
                Text(fill.startDay?.toString() ?: "开始日期")
            }
            TextButton(onClick = { pickDate(ctx, fill.endDay ?: LocalDate.now()) { change(fill.copy(endDay = it)) } }) {
                Text(fill.endDay?.toString() ?: "结束日期")
            }
            TextButton(onClick = { change(fill.copy(startDay = null, endDay = null)) }) { Text("全部") }
        }
    }
    if (!zip) {
        Choice("复盘", fill.reviews) { change(fill.copy(reviews = it)) }
        Choice("笔记本", fill.notebooks) { change(fill.copy(notebooks = it)) }
        if (fill.notebooks) Input(fill.bookName, "指定笔记本全名（留空为全部）") { change(fill.copy(bookName = it)) }
    }
    if (fill.diaries) {
        Choice("补齐空栏目和缺失快照", fill.text) { change(fill.copy(text = it)) }
        Choice("补齐未评分日记", fill.score) { change(fill.copy(score = it)) }
        Choice("合并心情、标签和收藏", fill.metadata) { change(fill.copy(metadata = it)) }
        Choice("按栏目补齐不重复的图片", fill.photos) { change(fill.copy(photos = it)) }
        Choice("恢复已删除的普通日记", fill.removed) { change(fill.copy(removed = it)) }
    }
}
