package app.ekagra.core

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

/** How history and settings move between devices. Same values as the Mac's `SyncMethod`. */
@Serializable
enum class SyncMethod {
    @SerialName("off") OFF,
    /** Apple only. Android never offers it, but reads it from a Mac's file. */
    @SerialName("iCloud") ICLOUD,
    @SerialName("folder") FOLDER,
}

/** On phones a break is always a notification; `fullScreen` is kept only so a Mac's value round-trips. */
@Serializable
enum class BreakAlert {
    @SerialName("fullScreen") FULL_SCREEN,
    @SerialName("notification") NOTIFICATION,
}

@Serializable
enum class ThemeId {
    @SerialName("aurora") AURORA,
    @SerialName("appleGlass") APPLE_GLASS,
    @SerialName("ink") INK,
    @SerialName("midnight") MIDNIGHT,
    @SerialName("forest") FOREST,
    @SerialName("porcelain") PORCELAIN,
    @SerialName("highContrast") HIGH_CONTRAST,
}

@Serializable
enum class AppearanceChoice {
    @SerialName("system") SYSTEM,
    @SerialName("light") LIGHT,
    @SerialName("dark") DARK,
}

/**
 * The settings every edition shares, with the Mac's JSON names (see `apple/Sources/EkagraCore/Settings.swift`).
 * Mac-only fields (shortcuts, menu-bar display, sound name) are ignored when read and never written.
 * Unknown enum values, like a removed theme, fall back to the default.
 */
@Serializable
data class EkagraSettings(
    val focusMinutes: Int = 25,
    val shortBreakMinutes: Int = 5,
    val longBreakMinutes: Int = 15,
    val roundsBeforeLongBreak: Int = 4,
    val breakAlert: BreakAlert = BreakAlert.NOTIFICATION,
    val headsUp: Boolean = true,
    val autoStartBreaks: Boolean = false,
    val autoStartFocus: Boolean = false,
    val playSound: Boolean = true,
    /** How this device syncs. Never taken from another device's settings. */
    val syncMethod: SyncMethod = SyncMethod.OFF,
    val theme: ThemeId = ThemeId.AURORA,
    val appearance: AppearanceChoice = AppearanceChoice.SYSTEM,
) {
    /** Same limits as the Mac. */
    fun clamped() = copy(
        focusMinutes = focusMinutes.coerceIn(1, 120),
        shortBreakMinutes = shortBreakMinutes.coerceIn(1, 30),
        longBreakMinutes = longBreakMinutes.coerceIn(1, 60),
        roundsBeforeLongBreak = roundsBeforeLongBreak.coerceIn(2, 8),
    )

    /** [other]'s choices, keeping what belongs to this device: how it syncs and how it alerts for a break. */
    fun adopting(other: EkagraSettings) =
        other.copy(syncMethod = syncMethod, breakAlert = breakAlert).clamped()
}
