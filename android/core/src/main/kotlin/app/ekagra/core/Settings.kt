package app.ekagra.core

import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder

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

/** Accepts current `"glass"` and legacy `"appleGlass"` sync identifiers, falling back to AURORA on unknown values. */
object ThemeIdSerializer : KSerializer<ThemeId> {
    override val descriptor = PrimitiveSerialDescriptor("ThemeId", PrimitiveKind.STRING)
    override fun serialize(encoder: Encoder, value: ThemeId) = encoder.encodeString(value.wireName)
    override fun deserialize(decoder: Decoder): ThemeId = when (decoder.decodeString()) {
        "aurora" -> ThemeId.AURORA
        "glass", "appleGlass" -> ThemeId.GLASS
        "ink" -> ThemeId.INK
        "midnight" -> ThemeId.MIDNIGHT
        "forest" -> ThemeId.FOREST
        "porcelain" -> ThemeId.PORCELAIN
        "highContrast" -> ThemeId.HIGH_CONTRAST
        else -> ThemeId.AURORA
    }
}

@Serializable(with = ThemeIdSerializer::class)
enum class ThemeId(val wireName: String) {
    AURORA("aurora"),
    GLASS("glass"),
    INK("ink"),
    MIDNIGHT("midnight"),
    FOREST("forest"),
    PORCELAIN("porcelain"),
    HIGH_CONTRAST("highContrast"),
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
