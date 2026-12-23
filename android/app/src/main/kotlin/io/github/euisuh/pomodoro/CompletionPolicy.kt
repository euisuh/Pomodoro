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
}
