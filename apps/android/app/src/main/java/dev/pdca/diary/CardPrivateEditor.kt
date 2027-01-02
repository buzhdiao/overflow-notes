@file:Suppress("DEPRECATION")

package dev.pdca.diary

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.input.key.*
import androidx.compose.ui.platform.*
import androidx.compose.ui.text.AnnotatedString

// Disable write access for both Compose clipboard interfaces, including text selection shortcuts.
@Composable internal fun PrivateEditing(content: @Composable () -> Unit) {
    val clipboard = LocalClipboard.current
    val legacy = LocalClipboardManager.current
    val toolbar = LocalTextToolbar.current
    val protected = remember(clipboard) {
        object : Clipboard by clipboard {
            override suspend fun setClipEntry(clipEntry: ClipEntry?) = Unit
        }
    }
    val protectedLegacy = remember(legacy) {
        object : ClipboardManager by legacy {
            override fun setText(annotatedString: AnnotatedString) = Unit
            override fun setClip(clipEntry: ClipEntry?) = Unit
        }
    }
    val selection = remember(toolbar) {
        object : TextToolbar by toolbar {
            override fun showMenu(rect: Rect, onCopyRequested: (() -> Unit)?, onPasteRequested: (() -> Unit)?,
                                  onCutRequested: (() -> Unit)?, onSelectAllRequested: (() -> Unit)?) {
                toolbar.showMenu(rect, null, onPasteRequested, null, onSelectAllRequested)
            }

            override fun showMenu(rect: Rect, onCopyRequested: (() -> Unit)?, onPasteRequested: (() -> Unit)?,
                                  onCutRequested: (() -> Unit)?, onSelectAllRequested: (() -> Unit)?,
                                  onAutofillRequested: (() -> Unit)?) {
                toolbar.showMenu(rect, null, onPasteRequested, null, onSelectAllRequested)
            }
        }
    }
    CompositionLocalProvider(LocalClipboard provides protected, LocalClipboardManager provides protectedLegacy,
        LocalTextToolbar provides selection) {
        Box(Modifier.onPreviewKeyEvent {
            (it.isCtrlPressed && it.key in listOf(Key.C, Key.X, Key.Insert)) || (it.isShiftPressed && it.key == Key.Delete)
        }) { content() }
    }
}

@Composable internal fun PrivateCardsEditor(vm: DiaryModel, doc: PrivateBody, save: (PrivateBody, Boolean) -> Unit) {
    var editing by remember { mutableStateOf<Int?>(null) }
    var deleting by remember { mutableStateOf<Int?>(null) }
    doc.items.forEachIndexed { i, card ->
        CardBlock {
            Heading(card.title)
            Writing(vm, card.text, "私密内容…") { save(doc.copy(items = doc.items.changed(i, card.copy(text = it))), false) }
            Row(Modifier.horizontalScroll(rememberScrollState())) {
                TextButton(onClick = { editing = i }) { Text("改名") }
                TextButton(onClick = { save(doc.move(i, -1), true) }, enabled = i > 0) { Text("上移") }
                TextButton(onClick = { save(doc.move(i, 1), true) }, enabled = i < doc.items.lastIndex) { Text("下移") }
                TextButton(onClick = { deleting = i }) { Text("删除") }
            }
        }
    }
    FilledTonalButton(onClick = { editing = doc.items.size }) { Text("＋ 添加私密文字卡片") }
    editing?.let { index ->
        val original = doc.items.getOrNull(index)
        var name by remember(index) { mutableStateOf(original?.title.orEmpty()) }
        Ask(if (original == null) "添加私密卡片" else "修改卡片名", { editing = null }, {
            val title = name.trim()
            if (title.isNotEmpty() && title.length <= 60) {
                val next = if (original == null) doc.items + PrivateTextCard(title, "")
                    else doc.items.changed(index, original.copy(title = title))
                save(doc.copy(items = next), true)
                editing = null
            }
        }) {
            PrivateEditing { Input(name, "名称，1 到 60 字") { name = it.take(60) } }
        }
    }
    deleting?.let { index ->
        Ask("删除这张私密卡片？", { deleting = null }, {
            save(doc.copy(items = doc.items.filterIndexed { i, _ -> i != index }), true)
            deleting = null
        }) { Text("可通过当日隐私历史恢复删除前的整篇内容。") }
    }
}
