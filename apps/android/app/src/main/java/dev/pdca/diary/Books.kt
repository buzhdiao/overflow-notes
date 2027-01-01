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

@Composable fun Books(vm: DiaryModel) {
    var selected by remember { mutableStateOf<JSONObject?>(null) }
    var create by remember { mutableStateOf(false) }
    val book = selected
    if (book != null) {
        BackHandler { selected = null }
        Notebook(vm, book) { selected = null }
        return
    }
    Sheet {
        Button(onClick = { create = true }) { Text("新建笔记本") }
        vm.data.books.forEach { b ->
            CardBlock {
                Heading(b.getString("name"))
                TextButton(onClick = { selected = b }) { Text(if (b.getString("salt").isEmpty()) "打开" else "解锁笔记本") }
            }
        }
    }
    if (create) {
        var name by remember { mutableStateOf("") }
        var pw by remember { mutableStateOf("") }
        var again by remember { mutableStateOf("") }
        Ask("新建笔记本", { create = false }, {
            if (name.isBlank() || pw != again || pw.isNotEmpty() && pw.length < 8) vm.say("请检查名称和密码")
            else {
                val uid = id()
                val title = name.trim()
                val password = pw
                vm.runJob({ create = false }) {
                    val row = if (password.isEmpty()) json("salt" to "", "proof" to "")
                        else credentials(uid, password).also { it.second.fill(0) }.first
                    put("book", uid, row.put("id", uid).put("name", title))
                }
            }
        }) {
            Input(name, "名称") { name = it }
            Caption("密码留空创建普通笔记本。加密笔记本密码至少 8 位，名称公开。")
            Password(pw) { pw = it }
            if (pw.isNotEmpty()) Password(again, "确认密码") { again = it }
        }
    }
}

private data class Note(val row: JSONObject, val title: String, val body: String)
private fun decode(row: JSONObject, uid: String, key: ByteArray): Note {
    val body = row.getString("content")
    if (key.isEmpty()) return Note(row, row.optString("title"), body)
    val a = JSONArray(Secrets.open(key, uid + "/" + row.getString("id"), body))
    return Note(row, a.getString(0), a.getString(1))
}

@Composable private fun Notebook(vm: DiaryModel, book: JSONObject, exit: () -> Unit) {
    val uid = book.getString("id")
    val title = book.getString("name")
    val secure = book.getString("salt").isNotEmpty()
    var secret by remember { mutableStateOf<ByteArray?>(if (secure) null else ByteArray(0)) }
    DisposableEffect(Unit) { onDispose { secret?.fill(0) } }
    val key = secret
    if (key == null) {
        Gate(vm, uid, title, book, false) { secret = it }
        return
    }
    var edit by remember { mutableStateOf<Note?>(null) }
    var trash by remember { mutableStateOf(false) }
    var query by remember { mutableStateOf("") }
    var tick by remember { mutableLongStateOf(0L) }
    if (secure && vm.data.settings["idle"] != "0") LaunchedEffect(tick, edit, query) {
        delay((vm.data.settings["idle"]?.toLongOrNull() ?: 5L) * 60000)
        exit()
    }
    val current = edit
    if (current != null) {
        BackHandler { edit = null }
        var snap by remember { mutableStateOf(true) }
        var history by remember { mutableStateOf<List<Note>?>(null) }
        val row = current.row
        val identity = row.getString("id")
        fun save(note: Note, remove: Boolean = false) {
            if (vm.busy) return
            val version = snap || remove
            snap = false
            edit = if (remove || trash) null else note
            vm.secureWrite(key) { k ->
                if (secure) checkActiveKey(uid, k)
                val now = System.currentTimeMillis()
                val data = JSONObject(row.toString()).put("updated", now)
                    .put("title", if (secure) "" else note.title)
                    .put("content", if (!secure) note.body else Secrets.seal(k, "$uid/$identity", JSONArray(listOf(note.title, note.body)).toString()))
                if (remove) data.put("deleted", now) else data.remove("deleted")
                if (secure) drafts.save("note", identity, data, version, remove)
                else transaction {
                    if (version) get("note", identity)?.let { remember("noteHistory", identity, it, remove) }
                    put("note", identity, data)
                }
            }
        }
        Sheet {
            TextButton(onClick = { edit = null }) { Text("返回 · $title") }
            CardBlock {
                if (trash) {
                    Heading(current.title)
                    Text(current.body)
                    Button(onClick = { save(current) }) { Text("恢复笔记") }
                } else {
                    Input(current.title, "标题") { save(current.copy(title = it)) }
                    var rendering by remember { mutableStateOf(false) }
                    TextButton(onClick = { rendering = !rendering; tick++ }) { Text(if (rendering) "继续编辑" else "Markdown 预览") }
                    if (rendering) MarkdownNote(current.body)
                    else Writing(vm, current.body, "记录此刻…") { save(current.copy(body = it)) }
                    Row {
                        TextButton(onClick = { save(current) }) { Text("保存") }
                        TextButton(onClick = { save(current, true) }) { Text("移入回收站") }
                        TextButton(onClick = { tick++; history = if (history == null) emptyList() else null }) { Text("历史版本") }
                    }
                }
            }
            if (history != null) {
                LaunchedEffect(identity) {
                    history = withContext(vm.app.disk) {
                        vm.app.store.rows("noteHistory").filter { it.getString("owner") == identity }
                            .sortedByDescending { it.getLong("time") }.mapNotNull {
                                runCatching { decode(it.getJSONObject("value"), uid, key) }.getOrNull()
                            }
                    }
                }
                history.orEmpty().forEach { old -> CardBlock {
                    Heading(old.title)
                    Text(old.body)
                    TextButton(onClick = { snap = true; save(old.copy(row = row)); history = null }) { Text("恢复此版本") }
                } }
            }
        }
        return
    }
    val notes by produceState<List<Note>>(emptyList(), trash) {
        value = withContext(vm.app.disk) {
            vm.app.store.rows("note").filter { it.getString("book") == uid && it.has("deleted") == trash }
                .sortedByDescending { it.optLong("updated") }.mapNotNull {
                    runCatching { decode(it, uid, key) }.onFailure { vm.say("有笔记无法读取") }.getOrNull()
                }
        }
    }
    LazyColumn(Modifier.fillMaxSize().padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        item {
            Heading(title)
            Row {
                TextButton(onClick = exit) { Text(if (secure) "锁定" else "返回") }
                TextButton(onClick = { trash = !trash; tick++ }) { Text(if (trash) "全部笔记" else "回收站") }
                if (!trash) Button(onClick = {
                    edit = Note(json("book" to uid, "id" to id(), "created" to System.currentTimeMillis(),
                        "pinned" to 0, "tags" to ""), "", "")
                }) { Text("写笔记") }
            }
            if (secure) Row {
                BioButton(vm, uid, book, key)
                ChangePassword(vm, uid, exit)
            }
            Input(query, "搜索本笔记本") { query = it }
        }
        items(notes.filter { (it.title + it.body).contains(query, true) }) { n ->
            CardBlock {
                TextButton(onClick = { edit = n }) { Text(n.title.ifBlank { "无标题" }) }
                Caption(n.body.take(85))
            }
        }
    }
}
