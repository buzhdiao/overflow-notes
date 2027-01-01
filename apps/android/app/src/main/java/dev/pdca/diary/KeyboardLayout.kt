package dev.pdca.diary

import android.content.pm.ApplicationInfo
import android.graphics.Rect
import android.util.Log
import android.view.ViewTreeObserver
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.ime
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat

// All coordinates are window pixels. A resized content view may already end above the IME.
internal fun keyboardOverlap(visible: Boolean, imeBottom: Int, windowBottom: Int, contentBottom: Int): Int {
    if (!visible) return 0
    val alreadyOutsideContent = (windowBottom - contentBottom).coerceAtLeast(0)
    return (imeBottom - alreadyOutsideContent).coerceAtLeast(0)
}

internal fun resolveKeyboardOverlap(
    rootVisible: Boolean?, rootBottom: Int, composeBottom: Int,
    windowBottom: Int, contentBottom: Int, obscured: Int?, systemBottom: Int
): Int {
    // A keyboard animation can end before the root snapshot updates. Only override
    // a visible IME when Compose and the visible display frame agree it has gone.
    if (rootVisible == true && composeBottom == 0 && obscured != null && obscured <= systemBottom) return 0
    val height = if (rootVisible == null) composeBottom else rootBottom
    return keyboardOverlap(rootVisible != false, height, windowBottom, contentBottom)
}

@Composable
internal fun rememberKeyboardInsets(): WindowInsets {
    val view = LocalView.current
    val density = LocalDensity.current
    val ime = WindowInsets.ime
    var bottom by remember(view) { mutableStateOf<Int?>(null) }
    val refresh = remember(view, ime, density) {
        val frame = Rect()
        val position = IntArray(2)
        fun update() {
            if (!view.isLaidOut || !view.isAttachedToWindow) return
            val insets = ViewCompat.getRootWindowInsets(view)
            val type = WindowInsetsCompat.Type.ime()
            val visible = insets?.isVisible(type)
            val composeBottom = ime.getBottom(density)
            var obscured: Int? = null
            if (visible == true && composeBottom == 0) {
                view.getWindowVisibleDisplayFrame(frame)
                view.getLocationOnScreen(position)
                if (!frame.isEmpty) obscured = (position[1] + view.height - frame.bottom).coerceAtLeast(0)
            }
            view.getLocationInWindow(position)
            bottom = resolveKeyboardOverlap(visible, insets?.getInsets(type)?.bottom ?: 0, composeBottom,
                view.rootView.height, position[1] + view.height, obscured,
                insets?.getInsets(WindowInsetsCompat.Type.systemBars())?.bottom ?: 0)
        }
        ::update
    }

    // A picker or a lock screen may interrupt the IME animation. Get a fresh window
    // snapshot on focus and layout instead of keeping the last animation frame.
    DisposableEffect(view, refresh) {
        val observer = view.viewTreeObserver
        val layout = ViewTreeObserver.OnGlobalLayoutListener { refresh() }
        val focus = ViewTreeObserver.OnWindowFocusChangeListener { focused ->
            if (focused) {
                ViewCompat.requestApplyInsets(view)
                refresh()
            }
        }
        observer.addOnGlobalLayoutListener(layout)
        observer.addOnWindowFocusChangeListener(focus)
        refresh()
        onDispose {
            if (observer.isAlive) {
                observer.removeOnGlobalLayoutListener(layout)
                observer.removeOnWindowFocusChangeListener(focus)
            }
        }
    }
    LaunchedEffect(view, ime, density) {
        snapshotFlow { ime.getBottom(density) }.collect { refresh() }
    }
    return bottom?.let { WindowInsets(bottom = it) } ?: ime
}


// Debug-only geometry, never log page names, text or other diary data.
@Composable
internal fun Modifier.traceViewport(): Modifier {
    val view = LocalView.current
    if (view.context.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE == 0) return this
    return onSizeChanged { size ->
        val root = ViewCompat.getRootWindowInsets(view)
        val ime = WindowInsetsCompat.Type.ime()
        Log.d("DiaryViewport", "window=${view.rootView.height} host=${view.height} content=${size.height} " +
            "imeVisible=${root?.isVisible(ime)} imeBottom=${root?.getInsets(ime)?.bottom}")
    }
}
