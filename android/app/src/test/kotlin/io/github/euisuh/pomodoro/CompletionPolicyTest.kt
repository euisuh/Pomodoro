package io.github.euisuh.pomodoro

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class CompletionPolicyTest {
    @Test
    fun deliveredNotificationSuppressesAudioOnlyForTheSameSession() {
        assertFalse(CompletionPolicy.shouldPlay("current", "current"))
        assertTrue(CompletionPolicy.shouldPlay("current", "previous"))
        assertTrue(CompletionPolicy.shouldPlay("current", null))
        assertTrue(CompletionPolicy.shouldPlay(null, "previous"))
    }

    @Test
    fun postsOnlyForActiveUndeliveredSessionsWithBackgroundPermission() {
        assertTrue(CompletionPolicy.shouldPost("current", "current", null, false, true))
        assertFalse(CompletionPolicy.shouldPost("current", "current", null, true, true))
        assertFalse(CompletionPolicy.shouldPost("current", "current", null, false, false))
        assertFalse(CompletionPolicy.shouldPost("old", "current", null, false, true))
        assertFalse(CompletionPolicy.shouldPost("current", "current", "current", false, true))
        assertFalse(CompletionPolicy.shouldPost("current", null, null, false, true))
    }

    @Test
    fun exactAlarmPermissionIsRequiredStartingAtApi31() {
        assertTrue(CompletionPolicy.useExactAlarm(30, false))
        assertFalse(CompletionPolicy.useExactAlarm(31, false))
        assertTrue(CompletionPolicy.useExactAlarm(31, true))
    }
}
