package dev.pdca.diary

import android.content.SharedPreferences
import java.lang.reflect.Proxy
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Test

class WrappedKeyTest {
    @Test fun requiresSuccessfulSynchronousCommit() {
        var success = false
        var commits = 0
        val editorType = SharedPreferences.Editor::class.java
        val editor = Proxy.newProxyInstance(javaClass.classLoader, arrayOf(editorType)) { self, method, args ->
            when (method.name) {
                "putString" -> {
                    assertEquals("db", args[0])
                    assertEquals("wrapped", args[1])
                    self
                }
                "commit" -> { commits++; success }
                else -> error("Unexpected editor call: ${method.name}")
            }
        }
        val type = SharedPreferences::class.java
        val prefs = Proxy.newProxyInstance(javaClass.classLoader, arrayOf(type)) { _, method, _ ->
            assertEquals("edit", method.name)
            editor
        } as SharedPreferences
        assertThrows(IllegalStateException::class.java) { saveWrappedKey(prefs, "wrapped") }
        success = true
        saveWrappedKey(prefs, "wrapped")
        assertEquals(2, commits)
    }
}
