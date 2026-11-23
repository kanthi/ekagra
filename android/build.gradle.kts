plugins {
    id("com.android.application") version "9.5.1" apply false
    // AGP 9 compiles Kotlin in Android modules itself; these pin the Kotlin version it uses and
    // build the pure-Kotlin :core module.
    id("org.jetbrains.kotlin.jvm") version "2.4.21" apply false
    id("org.jetbrains.kotlin.plugin.compose") version "2.4.21" apply false
    id("org.jetbrains.kotlin.plugin.serialization") version "2.4.21" apply false
}
