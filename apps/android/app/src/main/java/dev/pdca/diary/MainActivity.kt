package dev.pdca.diary



import android.content.*
import android.os.Bundle
import android.view.WindowManager
import android.widget.Toast
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.*
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.fragment.app.FragmentActivity
import androidx.core.content.ContextCompat
import kotlinx.coroutines.delay
import java.time.LocalDate

class MainActivity : FragmentActivity() {
    private val vm by viewModels<DiaryModel>()
    private val screen = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (intent.action == Intent.ACTION_SCREEN_OFF) vm.hide()
            if (intent.action == Intent.ACTION_DATE_CHANGED && vm.foreground) vm.morning()
        }
    }
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        ContextCompat.registerReceiver(this, screen, IntentFilter(Intent.ACTION_SCREEN_OFF).apply {
            addAction(Intent.ACTION_DATE_CHANGED)
        }, ContextCompat.RECEIVER_NOT_EXPORTED)
        setContent { DiaryRoot(vm) }
    }
    override fun onUserInteraction() {
        super.onUserInteraction()
        vm.touch()
    }
    override fun onResume() {
        super.onResume()
        vm.foreground = true
        vm.morning()
    }
    override fun onStop() {
        vm.hide()
        super.onStop()
    }
    override fun onDestroy() { unregisterReceiver(screen); super.onDestroy() }
}

val accent = Color(0xff196857)
private val dayColors = lightColorScheme(
    primary = accent, secondary = Color(0xff98612f), background = Color(0xfff6f6ef),
    surface = Color(0xfffffef9), surfaceContainer = Color(0xfff0f2ea),
    secondaryContainer = Color(0xffdcece3), onSecondaryContainer = Color(0xff0e5042),
    onBackground = Color(0xff17372f), onSurface = Color(0xff19372f),
    outline = Color(0xffbfcac3), outlineVariant = Color(0xffe0e5dc))
private val nightColors = darkColorScheme(primary = Color(0xff8bd8be), background = Color(0xff101b19),
    surface = Color(0xff1c2a26), secondaryContainer = Color(0xff214f41), onSecondaryContainer = Color(0xffc5eddb))

val labels = listOf("日记", "回顾", "复盘", "笔记本")
val symbols = listOf(Icons.Default.Edit, Icons.Default.Search, Icons.Default.CheckCircle, Icons.AutoMirrored.Filled.List)

@Composable fun DiaryRoot(vm: DiaryModel) {
    val ctx = LocalContext.current
    val dark = when (vm.data.settings["dark"]) { "1" -> true; "0" -> false; else -> isSystemInDarkTheme() }
    CompositionLocalProvider(LocalActions provides actions(vm)) {
    val scheme = remember(dark, vm.data.settings) {
        (if (dark) nightColors else dayColors).personalize(vm.data.settings, dark)
    }
    MaterialTheme(colorScheme = scheme) {
        LaunchedEffect(vm.session, vm.locked, vm.data.settings["appIdle"]) {
            val minutes = vm.data.settings["appIdle"]?.toLongOrNull() ?: 0L
            if (vm.locked || minutes !in 1L..30L) return@LaunchedEffect
            vm.touch()
            while (!vm.locked) {
                val remaining = vm.idleRemaining(minutes)
                if (remaining <= 0) { vm.home(); break }
                delay(remaining)
            }
        }
        LaunchedEffect(vm.foreground, vm.locked, vm.ready) {
            if (!vm.foreground || vm.locked || !vm.ready) return@LaunchedEffect
            while (true) {
                val now = java.time.ZonedDateTime.now()
                val next = if (now.hour == 0) now.toLocalDate().atTime(1, 0).atZone(now.zone)
                    else now.toLocalDate().plusDays(1).atStartOfDay(now.zone)
                delay(java.time.Duration.between(now, next).toMillis().coerceAtLeast(1000))
                vm.morning()
                if (vm.date != LocalDate.now()) vm.say("新的一天已开始，点击「今天」切换")
            }
        }
        LaunchedEffect(vm) { vm.messages.collect { Toast.makeText(ctx, it, Toast.LENGTH_LONG).show() } }
        Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.background) {
            when {
                !vm.foreground -> Unit
                !vm.ready -> Column(Modifier.safeDrawingPadding().padding(32.dp)) {
                    Text(vm.status)
                    if (vm.status.startsWith("无法")) Button(onClick = vm::start) { Text("重试") }
                }
                vm.locked -> Entrance(vm)
                else -> DiaryScaffold(vm)
            }
        }
    }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable private fun DiaryScaffold(vm: DiaryModel) {
    val nav = vm.page in pages
    val title = when (vm.page) {
        Page.Settings -> "设置"
        Page.Archive -> "备份与迁移"
        Page.History -> "历史与回收站"
        Page.Album -> "日记相册"
        Page.Private -> vm.date.toString()
        else -> if (vm.page == Page.Diary) "PDCA 日记" else labels[pages.indexOf(vm.page)]
    }
    fun back() = if (nav) vm.home() else vm.go(if (vm.page == Page.Archive) Page.Settings else Page.Diary)
    BackHandler { back() }
    Scaffold(
        topBar = {
            TopAppBar(
                colors = TopAppBarDefaults.topAppBarColors(containerColor = MaterialTheme.colorScheme.background),
                title = { Text(title, fontWeight = FontWeight.Bold, fontSize = 23.sp) },
                navigationIcon = {
                    if (nav) IconAction("首页", Icons.Default.Home, vm::home)
                    else IconAction("返回", Icons.AutoMirrored.Filled.ArrowBack) { back() }
                },
                actions = {
                    if (vm.page == Page.Diary) {
                        TextButton(onClick = { if (vm.failed) vm.change(vm.entry) }) { Text(vm.status, fontSize = 12.sp) }
                        IconAction("历史", Icons.Default.DateRange) { vm.go(Page.History) }
                    }
                    if (nav) IconAction("设置", Icons.Default.Settings) { vm.go(Page.Settings) }
                })
        },
        bottomBar = {
            if (nav) NavigationBar(containerColor = MaterialTheme.colorScheme.surface) {
                pages.forEachIndexed { i, p -> NavigationBarItem(vm.page == p,
                    { if (p != vm.page) vm.go(p) }, { Icon(symbols[i], labels[i]) },
                    label = { Text(labels[i]) }) }
            }
        }
    ) { padding ->
        // Scaffold and the keyboard overlap at the bottom. Reserve their union.
        Box(Modifier.fillMaxSize().padding(padding).consumeWindowInsets(padding)
            .windowInsetsPadding(rememberKeyboardInsets()).traceViewport()) {
            key(vm.page, vm.date, vm.session) {
                when (vm.page) {
                    Page.Diary -> Editor(vm)
                    Page.Browse -> Browse(vm)
                    Page.Review -> Reviews(vm)
                    Page.Books -> Books(vm)
                    Page.Private -> PrivatePage(vm)
                    Page.Settings -> Settings(vm)
                    Page.Archive -> ArchivePage(vm)
                    Page.Album -> Album(vm)
                    Page.History -> History(vm)
                }
            }
            if (vm.busy) LinearProgressIndicator(Modifier.fillMaxWidth())
        }
    }
}

@Composable fun IconAction(text: String, icon: ImageVector, action: () -> Unit) {
    IconButton(onClick = action) { Icon(icon, text, tint = MaterialTheme.colorScheme.primary) }
}
@Composable fun CardBlock(body: @Composable ColumnScope.() -> Unit) {
    Surface(Modifier.fillMaxWidth(), shape = RoundedCornerShape(20.dp), color = MaterialTheme.colorScheme.surface) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp), content = body)
    }
}
@Composable fun Sheet(body: @Composable ColumnScope.() -> Unit) {
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp), content = body)
}
@Composable fun Heading(text: String) = Text(text, fontWeight = FontWeight.Bold,
    color = MaterialTheme.colorScheme.primary, fontSize = 17.sp)
@Composable fun Caption(text: String) = Text(text, color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 13.sp)
@Composable fun Input(value: String, label: String, change: (String) -> Unit) {
    OutlinedTextField(value, change, Modifier.fillMaxWidth(), label = { Text(label) },
        singleLine = true, shape = RoundedCornerShape(14.dp))
}
@Composable fun Ask(title: String, cancel: () -> Unit, accept: () -> Unit, body: @Composable ColumnScope.() -> Unit) {
    AlertDialog(onDismissRequest = cancel, title = { Text(title) },
        text = { Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp), content = body) },
        confirmButton = { TextButton(onClick = accept) { Text("确定") } },
        dismissButton = { TextButton(onClick = cancel) { Text("取消") } })
}

@Composable private fun Entrance(vm: DiaryModel) {
    val target = vm.destination
    val colors = MaterialTheme.colorScheme
    Column(Modifier.fillMaxSize().systemBarsPadding().windowInsetsPadding(rememberKeyboardInsets()).traceViewport()) {
        if (target != null) {
            BackHandler { vm.home() }
            TextButton(onClick = vm::home) {
                Icon(Icons.AutoMirrored.Filled.ArrowBack, null)
                Text("返回首页")
            }
            val token = vm.session
            key(token, target) {
                val setup = vm.appLock == null
                val name = labels.getOrNull(pages.indexOf(target)) ?: "应用"
                Gate(vm, "app", if (setup) "首次使用 · 设置应用密码" else "进入$name", vm.appLock, setup) {
                    it.fill(0)
                    vm.enter(token)
                }
            }
        } else {
            Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(24.dp),
                verticalArrangement = Arrangement.spacedBy(16.dp, Alignment.CenterVertically)) {
                Text("PDCA 日记", fontSize = 32.sp, fontWeight = FontWeight.Bold)
                Text("选择栏目后输入应用密码", color = colors.onSurfaceVariant)
                pages.indices.chunked(2).forEach { pair ->
                    Row(horizontalArrangement = Arrangement.spacedBy(14.dp), modifier = Modifier.height(IntrinsicSize.Min)) {
                        pair.forEach { i ->
                            Card(onClick = { vm.choose(pages[i]) },
                                modifier = Modifier.weight(1f).fillMaxHeight(),
                                shape = RoundedCornerShape(22.dp),
                                colors = CardDefaults.cardColors(containerColor = colors.surfaceContainer)) {
                                Column(Modifier.padding(22.dp), verticalArrangement = Arrangement.spacedBy(30.dp)) {
                                    Icon(symbols[i], null, Modifier.size(30.dp), tint = colors.primary)
                                    Text(labels[i], fontSize = 20.sp, fontWeight = FontWeight.SemiBold)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
