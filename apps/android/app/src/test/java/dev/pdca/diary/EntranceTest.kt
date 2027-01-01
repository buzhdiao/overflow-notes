package dev.pdca.diary

import org.junit.Assert.*
import org.junit.Test

class EntranceTest {
    @Test fun onlySelectedModuleOpensAfterAuthentication() {
        val state = EntranceState()
        assertNull(state.authenticated(state.session))
        for (target in listOf(Page.Diary, Page.Browse, Page.Review, Page.Books)) {
            assertTrue(state.locked)
            assertNull(state.destination)
            state.choose(Page.Private)
            assertNull(state.destination)
            state.choose(target)
            assertTrue(state.locked)
            assertEquals(target, state.authenticated(state.session))
            assertFalse(state.locked)
            state.lock()
        }
    }

    @Test fun staleVerificationCannotEnterAfterCancelOrScreenOff() {
        val state = EntranceState()
        state.choose(Page.Books)
        val token = state.session
        state.lock()
        state.choose(Page.Diary)
        assertNull(state.authenticated(token))
        assertTrue(state.locked)
        assertEquals(Page.Diary, state.authenticated(state.session))
        state.lock(Page.Archive)
        assertTrue(state.locked)
        assertEquals(Page.Archive, state.authenticated(state.session))
        state.lock(Page.Private)
        assertNull(state.destination)
    }
}
