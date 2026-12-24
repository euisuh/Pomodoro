package io.github.euisuh.pomodoro

import org.junit.Assert.assertEquals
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

    @Test
    fun bootRearmsFutureDeadlineAndPostsExpiredOne() {
        assertEquals(
            CompletionPolicy.Boot.Arm(5_000),
            CompletionPolicy.onBoot("a", 15_000, 10_000, null)
        )
        assertEquals(CompletionPolicy.Boot.PostNow, CompletionPolicy.onBoot("a", 10_000, 10_000, "old"))
    }

    @Test
    fun bootSkipsMissingOrAlreadyDeliveredSession() {
        assertEquals(CompletionPolicy.Boot.Skip, CompletionPolicy.onBoot(null, 15_000, 10_000, null))
        assertEquals(CompletionPolicy.Boot.Skip, CompletionPolicy.onBoot("a", null, 10_000, null))
        assertEquals(CompletionPolicy.Boot.Skip, CompletionPolicy.onBoot("a", 1, 10_000, "a"))
    }
}
