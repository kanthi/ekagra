// Ekagra's rules without Android: the timer, settings, and the backup/sync file format.
// Kept free of Android so its tests run on the JVM and match apple/Sources/EkagraCore.
plugins {
    id("org.jetbrains.kotlin.jvm")
    id("org.jetbrains.kotlin.plugin.serialization")
}

// Java 17 bytecode, built by whatever JDK runs Gradle (Android Studio's own is fine).
java {
    sourceCompatibility = JavaVersion.VERSION_17
    targetCompatibility = JavaVersion.VERSION_17
}
kotlin {
    compilerOptions { jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17) }
}

dependencies {
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.8.1")
    testImplementation("junit:junit:4.13.2")
}

tasks.test {
    // Lets tests find shared/fixtures/ at the repo root.
    systemProperty("ekagra.repoRoot", rootProject.projectDir.parentFile.absolutePath)
}
