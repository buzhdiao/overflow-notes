package dev.pdca.diary

import org.junit.Assert.*
import org.junit.Test

class CardPrivateTest {
    private val marker = "PDCA-PRIVATE-CARDS:1\n"

    @Test fun legacyTextAndMalformedPrefixedRowsAreNeverDiscarded() {
        for (value in listOf("", "旧的日记\n文字", marker, marker + "普通正文", marker + "{}",
            marker + """{"body":123,"items":[{"title":"a","text":"b"}]}""",
            marker + """{"body":"","items":[{"title":"a"}]}""",
            marker + """{"body":"","items":[{"title":"a","text":"b"}]}extra""")) {
            val document = PrivateBody.decode(value)
            assertEquals(value, document.body)
            assertTrue(document.items.isEmpty())
            assertEquals(value, PrivateBody.decode(document.encoded()).body)
            if (!value.startsWith(marker)) assertEquals(value, document.encoded())
        }
    }

    @Test fun separateCardNamesStayInsideTheSealedPrivateBody() {
        val doc = PrivateBody("原有正文", listOf(
            PrivateTextCard("私密标题", "文字\n第二行"), PrivateTextCard("第二张", "🌕")
        ))
        val raw = doc.encoded()
        assertTrue(raw.startsWith(marker))
        assertEquals(doc, PrivateBody.decode(raw))
        val key = Secrets.random()
        val identity = "private-diary/2027-01-02"
        val encrypted = Secrets.seal(key, identity, raw)
        assertFalse(encrypted.contains("私密标题"))
        val restored = PrivateBody.decode(Secrets.open(key, identity, encrypted))
        assertEquals(doc, restored)
        assertEquals("原有正文\n\n私密标题\n文字\n第二行\n\n第二张\n🌕", restored.preview())
        val moved = restored.move(0, 1)
        assertEquals("第二张", moved.items.first().title)
        assertEquals(doc, moved.move(1, -1))
        assertEquals("原有正文", moved.copy(items = emptyList()).encoded())
    }

    @Test fun escapesPlainTextThatLooksLikeAPrivateEnvelope() {
        val raw = marker + """{"body":"原文","items":[]}"""
        val typed = PrivateBody(raw)
        assertNotEquals(raw, typed.encoded())
        assertEquals(typed, PrivateBody.decode(typed.encoded()))
        assertEquals("原文", PrivateBody.decode(raw).body)
    }

    @Test fun readsCrossPlatformObjectOrder() {
        val wire = marker + """{"items":[{"text":"正文","title":"中文"}],"body":"旧文"}"""
        assertEquals(PrivateBody("旧文", listOf(PrivateTextCard("中文", "正文"))), PrivateBody.decode(wire))
    }
}
