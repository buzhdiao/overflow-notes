package dev.pdca.diary

import android.security.keystore.KeyProperties
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.activity.compose.LocalActivity
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.core.content.ContextCompat
import kotlinx.coroutines.*
import org.json.JSONObject
import javax.crypto.Cipher
import javax.crypto.spec.GCMParameterSpec

@Composable fun Password(value: String, hint: String = "密码", change: (String) -> Unit) {
    OutlinedTextField(value, change, Modifier.fillMaxWidth(), label = { Text(hint) },
        singleLine = true, visualTransformation = PasswordVisualTransformation())
}

fun credentials(scope: String, password: String): Pair<JSONObject, ByteArray> {
    require(password.length >= 8)
    val salt = Secrets.random()
    val key = Secrets.derive(password, salt)
    val proof = Secrets.seal(key, scope, proofFor(scope))
    return json("salt" to Secrets.encode(salt), (if (scope == PRIVATE) "encrypted" else "proof") to proof) to key
}

private fun unlock(store: Store, scope: String, row: JSONObject, password: String): ByteArray {
    val attempts = store.get("attempts", scope)
    val now = System.currentTimeMillis()
    require((attempts?.optLong("until") ?: 0L) <= now) { "尝试过于频繁，请稍后重试" }
    val key = Secrets.derive(password, Secrets.decode(row.getString("salt")))
    try {
        val proof = row.getString(if (scope == PRIVATE) "encrypted" else "proof")
        require(Secrets.open(key, scope, proof) == proofFor(scope))
    } catch (_: Exception) {
        key.fill(0)
        val n = (attempts?.optInt("n") ?: 0) + 1
        store.put("attempts", scope, json("n" to n, "until" to now + if (n >= 3) 30000L else 0L))
        throw IllegalArgumentException("密码错误或加密记录不可用")
    }
    store.delete("attempts", scope)
    return key
}

private fun biometric(vm: DiaryModel, ctx: MainActivity, scope: String, proof: JSONObject,
                      key: ByteArray?, onSuccess: (ByteArray) -> Unit) {
    if (scope == PRIVATE) return
    val token = vm.session
    val prefs = ctx.getSharedPreferences("biometric", 0)
    val cipher = Cipher.getInstance("AES/GCM/NoPadding")
    val alias = "pdca.bio.$scope"
    var data = byteArrayOf()
    try {
        val device = deviceKey(alias, true)
        if (key != null) cipher.init(Cipher.ENCRYPT_MODE, device)
        else {
            data = Secrets.decode(prefs.getString(scope, null) ?: error("尚未启用"))
            cipher.init(Cipher.DECRYPT_MODE, device, GCMParameterSpec(128, data, 0, 12))
        }
        val info = BiometricPrompt.PromptInfo.Builder()
            .setTitle(if (key == null) "验证身份" else "开启生物识别")
            .setAllowedAuthenticators(BiometricManager.Authenticators.BIOMETRIC_STRONG)
            .setNegativeButtonText("取消").build()
        val callback = object : BiometricPrompt.AuthenticationCallback() {
            override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) {
                if (vm.session != token || !vm.foreground) return
                try {
                    val c = result.cryptoObject!!.cipher!!
                    if (key != null) {
                        prefs.edit().putString(scope, Secrets.encode(c.iv + c.doFinal(key))).apply()
                        vm.say("生物识别已开启")
                    } else {
                        val k = c.doFinal(data, 12, data.size - 12)
                        require(Secrets.open(k, scope, proof.getString("proof")) == proofFor(scope))
                        onSuccess(k)
                    }
                } catch (_: Exception) { vm.say("请使用密码重新验证") }
            }
        }
        BiometricPrompt(ctx, ContextCompat.getMainExecutor(ctx), callback).authenticate(info, BiometricPrompt.CryptoObject(cipher))
    } catch (_: Exception) { vm.say("生物识别不可用，请使用密码") }
}

@Composable fun BioButton(vm: DiaryModel, scope: String, proof: JSONObject, key: ByteArray) {
    val ctx = LocalActivity.current as MainActivity
    val prefs = ctx.getSharedPreferences("biometric", 0)
    TextButton(onClick = {
        if (prefs.contains(scope)) {
            prefs.edit().remove(scope).apply()
            vm.say("生物识别已关闭")
        } else biometric(vm, ctx, scope, proof, key) {}
    }) { Text("开关生物识别") }
}

@Composable fun Gate(vm: DiaryModel, scope: String, title: String, proof: JSONObject?, setup: Boolean,
                     success: (ByteArray) -> Unit) {
    val ctx = LocalActivity.current as MainActivity
    val work = rememberCoroutineScope()
    var password by remember(scope) { mutableStateOf("") }
    var repeat by remember(scope) { mutableStateOf("") }
    var loading by remember { mutableStateOf(false) }
    Sheet {
        Spacer(Modifier.statusBarsPadding())
        CardBlock {
            Heading(title)
            if (setup) Caption("设置独立密码，至少 8 位。遗忘后无法通过备份密码找回。")
            Password(password) { password = it }
            if (setup) Password(repeat, "再次输入密码") { repeat = it }
            Button(enabled = !loading && password.isNotEmpty(), onClick = {
                if (setup && (password.length < 8 || password != repeat)) {
                    vm.say("请检查密码长度和两次输入")
                    return@Button
                }
                val provided = password
                password = ""; repeat = ""; loading = true
                val token = vm.session
                work.launch {
                    try {
                        val key = withContext(vm.app.disk) {
                            if (setup) {
                                val (record, secret) = credentials(scope, provided)
                                when (scope) {
                                    PRIVATE -> {
                                        check(vm.app.store.get("private","key") == null)
                                        vm.app.store.put("private","key",record.put("stamp","key"))
                                    }
                                    "app" -> {
                                        vm.app.store.put("lock", "app", record)
                                        withContext(NonCancellable + Dispatchers.Main) {
                                            vm.appLock = record
                                            if (vm.session != token || !vm.foreground) vm.locked = true
                                        }
                                    }
                                }
                                secret
                            } else unlock(vm.app.store, scope, requireNotNull(proof), provided)
                        }
                        if (token == vm.session && vm.foreground) success(key) else key.fill(0)
                    } catch (e: Exception) {
                        vm.say(if (e is IllegalArgumentException) e.message ?: "无法验证" else "无法验证，请重试")
                    } finally { loading = false }
                }
            }) { Text(if (setup) "设置密码" else "解锁") }
            if (scope != PRIVATE && scope != "app" && proof != null && ctx.getSharedPreferences("biometric", 0).contains(scope)) {
                TextButton(onClick = { biometric(vm, ctx, scope, proof, null, success) }) { Text("生物识别") }
            }
        }
    }
}

@Composable fun PrivatePage(vm: DiaryModel) {
    val stamp = vm.date.toString()
    var proof by remember { mutableStateOf<JSONObject?>(null) }
    var ready by remember { mutableStateOf(false) }
    var key by remember { mutableStateOf<ByteArray?>(null) }
    LaunchedEffect(Unit) { proof = withContext(vm.app.disk) { vm.app.store.get("private", "key") }; ready = true }
    DisposableEffect(Unit) { onDispose { key?.fill(0) } }
    if (!ready) return
    val secret = key
    if (secret == null) {
        Gate(vm, PRIVATE, "隐私日记", proof, proof == null) { key = it }
        return
    }
    var text by remember { mutableStateOf("") }
    var loaded by remember { mutableStateOf(false) }
    var history by remember { mutableStateOf<List<JSONObject>>(emptyList()) }
    var show by remember { mutableStateOf(false) }
    var confirm by remember { mutableStateOf(false) }
    var erase by remember { mutableStateOf(false) }
    var last by remember { mutableLongStateOf(0) }
    val identity = "private-diary/$stamp"
    val scope = rememberCoroutineScope()
    LaunchedEffect(secret) {
        runCatching {
            text = withContext(vm.app.disk) { vm.app.store.get("private", stamp)?.let {
                Secrets.open(secret, identity, it.getString("encrypted"))
            }.orEmpty() }
            loaded = true
        }.onFailure { vm.say("无法读取当日内容，请重新解锁") }
    }
    fun save(value: String, trash: Boolean = false) {
        text = value
        val now = System.currentTimeMillis()
        val snapshot = trash || now - last > 300000
        if (snapshot) last = now
        vm.secureWrite(secret) { k ->
            val old = get("private", stamp)
            if (snapshot && old != null) remember("privateHistory", stamp, old, trash)
            if (trash) {
                delete("private", stamp)
                put("privateDeleted", stamp, json())
            } else {
                put("private", stamp, json("stamp" to stamp, "salt" to "",
                    "encrypted" to Secrets.seal(k, identity, value)))
                delete("privateDeleted", stamp)
            }
        }
    }
    if (!loaded) return
    Sheet {
        CardBlock {
            Heading("隐私日记")
            Caption("独立密码保护 · 熄屏或离开应用后退出")
            Writing(vm, text, "只写给自己…") { save(it) }
            Row {
                TextButton(onClick = { save(text) }) { Text("保存") }
                TextButton(onClick = { scope.launch {
                    history = withContext(vm.app.disk) { vm.app.store.rows("privateHistory").filter {
                        it.getString("owner") == stamp }.sortedByDescending { it.getLong("time") } }
                    show = !show
                } }) { Text("历史与回收站") }
                TextButton(onClick = { confirm = true }) { Text("删除") }
            }
        }
        if (show) {
            TextButton(onClick = { erase = true }) { Text("永久清除当日全部隐私记录") }
            for (row in history) CardBlock {
                val value = remember(row) { Secrets.open(secret, identity, row.getJSONObject("value").getString("encrypted")) }
                Caption(if (row.optBoolean("trash")) "已删除" else "历史版本")
                Text(value)
                TextButton(onClick = { last = 0; save(value); show = false }) { Text("恢复") }
            }
        }
    }
    if (confirm) Ask("移到回收站？", { confirm = false }, { save("", true); confirm = false; show = false }) {
        Text("本机保留历史 30 天。")
    }
    if (erase) Ask("永久清除当天隐私日记？", { erase = false }, {
        vm.runJob({ erase = false; show = false; history = emptyList(); text = "" }) {
            transaction {
                delete("private", stamp)
                put("privateDeleted", stamp, json())
                rows("privateHistory").filter { it.getString("owner") == stamp }.forEach { delete("privateHistory", it.getString("id")) }
            }
        }
    }) { Text("正文和历史均会删除，已导出的备份不受影响。") }
}

fun DiaryModel.secureWrite(secret: ByteArray, write: Store.(ByteArray) -> Unit) {
    val key = secret.copyOf()
    app.scope.launch {
        try {
            app.store.transaction { app.store.write(key) }
            withContext(Dispatchers.Main) { queueBackup() }
        } catch (_: Exception) { say("保存失败，请检查空间后重试") }
        finally { key.fill(0) }
    }
}
