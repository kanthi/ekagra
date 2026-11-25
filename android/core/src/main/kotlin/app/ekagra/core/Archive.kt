package app.ekagra.core

import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.time.Instant
import java.time.temporal.ChronoUnit

/**
 * ISO 8601 in whole seconds with a `Z`, e.g. `2026-11-20T09:00:00Z`, which is what the Mac writes.
 * Fractions are dropped on write because the Mac's reader rejects them.
 */
object IsoSecondsSerializer : KSerializer<Instant> {
    override val descriptor = PrimitiveSerialDescriptor("IsoInstant", PrimitiveKind.STRING)
    override fun serialize(encoder: Encoder, value: Instant) =
        encoder.encodeString(value.truncatedTo(ChronoUnit.SECONDS).toString())
    override fun deserialize(decoder: Decoder): Instant = Instant.parse(decoder.decodeString())
}

/** One finished focus stretch. */
@Serializable
data class HistoryRecord(
    @Serializable(IsoSecondsSerializer::class) val start: Instant,
    @Serializable(IsoSecondsSerializer::class) val end: Instant,
    val seconds: Double,
    val label: String = "",
    val countsAsInterval: Boolean = true,
) {
    /** Same stretch = same start second and same whole seconds. Matches the Mac's `HistoryRecord.key`. */
    val key: String
        get() {
            val startSecond = start.epochSecond + if (start.nano >= 500_000_000) 1 else 0
            return "$startSecond/${Math.round(seconds)}"
        }
    companion object {
        const val MAX_SECONDS = 86_400.0
        const val MAX_LABEL_LENGTH = 500
        const val MAX_RECORDS_PER_MERGE = 100_000
        const val MIN_EPOCH_SECOND = 0L
        const val MAX_EPOCH_SECOND = 4_102_444_800L // 2100-01-01T00:00:00Z
    }
}

@Serializable
data class Device(val id: String, val name: String)

/**
 * The backup and sync file, format 1. Spec: `shared/sync-format.md`.
 * Each device writes only its own `<folder>/Ekagra Sync/<Name>-<id8>.ekagra.json`.
 */
@Serializable
data class EkagraArchive(
    val app: String = APP,
    val format: Int = CURRENT_FORMAT,
    @Serializable(IsoSecondsSerializer::class) val savedAt: Instant,
    val device: Device,
    /** null when the file carries history only. */
    val settings: EkagraSettings? = null,
    @Serializable(IsoSecondsSerializer::class) val settingsChangedAt: Instant? = null,
    val history: List<HistoryRecord>,
) {
    sealed class ReadError(message: String) : Exception(message) {
        object NotEkagra : ReadError("This isn't an Ekagra backup file.")
        data class NewerFormat(val format: Int) :
            ReadError("This file was made by a newer Ekagra (format $format). Update Ekagra to read it.")
    }

    fun encoded(): String = json.encodeToString(serializer(), this)

    companion object {
        const val APP = "Ekagra"
        const val CURRENT_FORMAT = 1

        val json = Json {
            ignoreUnknownKeys = true
            coerceInputValues = true
            encodeDefaults = true
            explicitNulls = false
            prettyPrint = true
        }

        fun decode(text: String): EkagraArchive {
            val root = runCatching { json.parseToJsonElement(text).jsonObject }.getOrNull()
                ?: throw ReadError.NotEkagra
            val app = runCatching { root["app"]?.jsonPrimitive?.content }.getOrNull()
            val format = runCatching { root["format"]?.jsonPrimitive?.intOrNull }.getOrNull()
            if (app != APP || format == null || format < 1) throw ReadError.NotEkagra
            if (format > CURRENT_FORMAT) throw ReadError.NewerFormat(format)
            return json.decodeFromJsonElement(serializer(), root)
        }
    }
}

/** Merge rules for Import and folder sync. Same as the Mac's `ArchiveMerge`. */
object ArchiveMerge {
    fun newRecords(incoming: List<HistoryRecord>, existingKeys: Set<String>): List<HistoryRecord> {
        val seen = existingKeys.toMutableSet()
        val out = ArrayList<HistoryRecord>()
        for (raw in incoming) {
            if (out.size >= HistoryRecord.MAX_RECORDS_PER_MERGE) break
            if (!raw.seconds.isFinite() || raw.seconds <= 0 || raw.seconds > HistoryRecord.MAX_SECONDS) continue
            if (raw.start.epochSecond < HistoryRecord.MIN_EPOCH_SECOND || raw.end.epochSecond > HistoryRecord.MAX_EPOCH_SECOND) continue
            if (raw.end < raw.start) continue
            val r = if (raw.label.length > HistoryRecord.MAX_LABEL_LENGTH) raw.copy(label = raw.label.take(HistoryRecord.MAX_LABEL_LENGTH)) else raw
            if (seen.add(r.key)) out.add(r)
        }
        return out
    }

    /** The newest settings among other devices' files, if newer than this device's. */
    fun newerSettings(
        than: Instant?,
        archives: List<EkagraArchive>,
        now: Instant = Instant.now(),
        maxFutureSkewSeconds: Long = 300,
    ): Pair<EkagraSettings, Instant>? {
        val latestAllowed = now.plusSeconds(maxFutureSkewSeconds)
        val best = archives.mapNotNull { a ->
            val s = a.settings ?: return@mapNotNull null
            val at = a.settingsChangedAt ?: return@mapNotNull null
            if (at.isAfter(latestAllowed)) return@mapNotNull null
            s to at
        }.maxByOrNull { it.second } ?: return null
        val effectiveAt = if (best.second.isAfter(now)) now else best.second
        return if (than != null && effectiveAt <= than) null else (best.first to effectiveAt)
    }
}
