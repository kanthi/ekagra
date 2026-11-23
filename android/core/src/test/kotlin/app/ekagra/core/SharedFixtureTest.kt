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
    }
}
