package dev.pdca.diary

import org.junit.Assert.assertEquals
import org.junit.Test

class KeyboardLayoutTest {
    @Test fun keyboardDismissedDuringBackgroundSwitch() {
        val visible = keyboardOverlap(true, 900, 2400, 2400)
        val hidden = keyboardOverlap(false, 900, 2400, 2400)
        assertEquals(900, visible)
        assertEquals(0, hidden)
    }

    @Test fun alreadyResizedContentDoesNotReserveKeyboardTwice() {
        assertEquals(0, keyboardOverlap(true, 900, 2400, 1500))
        assertEquals(600, keyboardOverlap(true, 900, 2400, 2100))
    }

    @Test fun floatingKeyboardAndWindowResize() {
        assertEquals(0, keyboardOverlap(true, 0, 1600, 1600))
        assertEquals(350, keyboardOverlap(true, 350, 1200, 1200))
        assertEquals(0, keyboardOverlap(false, 0, 1200, 1200))
    }

    @Test fun staleVisibleFlagAfterReturningFromPicker() {
        // The IME is gone, only the system navigation bar obscures the content.
        assertEquals(0, resolveKeyboardOverlap(true, 900, 0, 2400, 2400, 96, 96))
        // A missing root snapshot must not reuse the last visible height.
        assertEquals(0, resolveKeyboardOverlap(null, 0, 0, 2400, 2400, null, 96))
    }

    @Test fun realKeyboardIsNotLostWhenInsetsArriveOutOfOrder() {
        assertEquals(900, resolveKeyboardOverlap(true, 900, 0, 2400, 2400, 900, 96))
        assertEquals(900, resolveKeyboardOverlap(null, 0, 900, 2400, 2400, null, 96))
        assertEquals(0, resolveKeyboardOverlap(false, 0, 900, 2400, 2400, 96, 96))
        assertEquals(900, resolveKeyboardOverlap(true, 900, 900, 2400, 2400, 0, 96))
    }
}
