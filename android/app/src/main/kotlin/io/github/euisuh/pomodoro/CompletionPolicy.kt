package io.github.euisuh.pomodoro

internal object CompletionPolicy {
    fun shouldPlay(session: String?, delivered: String?): Boolean =
        session == null || session != delivered

    fun shouldPost(
        session: String,
        active: String?,
        delivered: String?,
        resumed: Boolean,
        permitted: Boolean
    ): Boolean = session == active && shouldPlay(session, delivered) && !resumed && permitted

    fun useExactAlarm(sdk: Int, permitted: Boolean): Boolean = sdk < 31 || permitted

    sealed class Boot {
        object Skip : Boot()
        object PostNow : Boot()
        data class Arm(val delayMs: Long) : Boot()
    }

    /** What to do after a reboot for the session saved by Dart (wall-clock `endAt`). */
    fun onBoot(completionId: String?, endAt: Long?, nowMs: Long, delivered: String?): Boot = when {
        completionId == null || endAt == null || !shouldPlay(completionId, delivered) -> Boot.Skip
        endAt <= nowMs -> Boot.PostNow
        else -> Boot.Arm(endAt - nowMs)
    }
}
