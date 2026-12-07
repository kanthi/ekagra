package app.ekagra.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Test
import java.io.File
import java.time.Instant

/** Reads `shared/fixtures/`, which the Mac tests read too. Expectations: `shared/fixtures/README.md`. */
class SharedFixtureTest {
    private fun fixture(name: String): String {
        val root = System.getProperty("ekagra.repoRoot") ?: error("run through Gradle")
        return File(root, "shared/fixtures/$name").readText()
    }

    @Test
    fun phoneArchive() {
        val a = EkagraArchive.decode(fixture("archive-v1-phone.json"))
        assertEquals("Ekagra", a.app)
        assertEquals(1, a.format)
        assertEquals(Device("3f2a9c1e-phone", "Pixel"), a.device)
        assertEquals(4, a.history.size)

        val added = ArchiveMerge.newRecords(a.history, emptySet())
        assertEquals(listOf("1795165200/1500", "1795168800/720"), added.map { it.key })

        val s = a.settings!!
        assertEquals(listOf(40, 8, 20, 3), listOf(s.focusMinutes, s.shortBreakMinutes, s.longBreakMinutes, s.roundsBeforeLongBreak))
        assertEquals(ThemeId.FOREST, s.theme)
        assertEquals(BreakAlert.NOTIFICATION, s.breakAlert)

        val mine = EkagraSettings(syncMethod = SyncMethod.OFF)
        val adopted = mine.adopting(s)
        assertEquals(40, adopted.focusMinutes)
        assertEquals(SyncMethod.OFF, adopted.syncMethod)
    }

    @Test
    fun roundTripWritesWholeSecondsAndReadsBack() {
        val t = Instant.parse("2026-11-20T09:00:00.700Z")
        val a = EkagraArchive(
            savedAt = t, device = Device("x", "Pixel"), settings = EkagraSettings(),
            history = listOf(HistoryRecord(t, t.plusSeconds(1500), 1500.0, "Essay", true)),
        )
        val text = a.encoded()
        check("\"2026-11-20T09:00:00Z\"" in text) { text }
        assertEquals("Pixel", EkagraArchive.decode(text).device.name)
    }

    @Test
    fun rejectsOtherFilesAndNewerFormats() {
        assertThrows(EkagraArchive.ReadError.NotEkagra::class.java) { EkagraArchive.decode("""{"hello":1}""") }
        assertThrows(EkagraArchive.ReadError.NotEkagra::class.java) { EkagraArchive.decode("not json") }
        val e = assertThrows(EkagraArchive.ReadError.NewerFormat::class.java) {
            EkagraArchive.decode("""{"app":"Ekagra","format":99}""")
        }
        assertEquals(99, e.format)
    }

    @Test
    fun removedThemeFallsBackToDefault() {
        val s = EkagraArchive.json.decodeFromString(EkagraSettings.serializer(), """{"theme":"ghatika"}""")
        assertEquals(ThemeId.AURORA, s.theme)
        val glass = EkagraArchive.json.decodeFromString(EkagraSettings.serializer(), """{"theme":"appleGlass"}""")
        assertEquals(ThemeId.GLASS, glass.theme)
    }

    @Test
    fun rejectsZeroAndNegativeFormats() {
        assertThrows(EkagraArchive.ReadError.NotEkagra::class.java) { EkagraArchive.decode("""{"app":"Ekagra","format":0}""") }
        assertThrows(EkagraArchive.ReadError.NotEkagra::class.java) { EkagraArchive.decode("""{"app":"Ekagra","format":-1}""") }
    }

    @Test
    fun rejectsExtremeSecondsAndClampsLongLabels() {
        val t = Instant.parse("2026-11-20T09:00:00Z")
        val incoming = listOf(
            HistoryRecord(t, t.plusSeconds(100), Double.NaN, "", true),
            HistoryRecord(t, t.plusSeconds(100), Double.POSITIVE_INFINITY, "", true),
            HistoryRecord(t, t.plusSeconds(90_000), 90_000.0, "", true),
            HistoryRecord(t, t.plusSeconds(1500), 1500.0, "a".repeat(1200), true),
        )
        val merged = ArchiveMerge.newRecords(incoming, emptySet())
        assertEquals(1, merged.size)
        assertEquals(HistoryRecord.MAX_LABEL_LENGTH, merged[0].label.length)
    }

    @Test
    fun ignoresFarFutureSettingsTimestamp() {
        val now = Instant.parse("2026-11-20T09:00:00Z")
        val farFuture = EkagraArchive(
            savedAt = now,
            device = Device("bad", "Bad"),
            settings = EkagraSettings(focusMinutes = 99),
            settingsChangedAt = now.plusSeconds(86_400L * 365),
            history = emptyList(),
        )
        val skewed = EkagraArchive(
            savedAt = now,
            device = Device("ok", "Ok"),
            settings = EkagraSettings(focusMinutes = 40),
            settingsChangedAt = now.plusSeconds(60),
            history = emptyList(),
        )
        assertEquals(null, ArchiveMerge.newerSettings(now.minusSeconds(100), listOf(farFuture), now = now))
        val winner = ArchiveMerge.newerSettings(now.minusSeconds(100), listOf(farFuture, skewed), now = now)
        assertEquals(40, winner?.first?.focusMinutes)
        assertEquals(now, winner?.second)
    }
}
