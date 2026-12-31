import java.util.Properties
import java.util.Base64
import java.net.URI

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val signingFile = rootProject.file("key.properties")
val releaseSigning = Properties().apply {
    if (signingFile.exists()) signingFile.inputStream().use { load(it) }
}
val releaseRequested = gradle.startParameter.taskNames.any {
    it.contains("release", ignoreCase = true)
}
fun validateAndroidRelease() {
    listOf("storeFile", "storePassword", "keyAlias", "keyPassword").forEach {
        require(!releaseSigning.getProperty(it).isNullOrBlank()) {
            "Release signing requires $it in android/key.properties"
        }
    }
    require(rootProject.file(releaseSigning.getProperty("storeFile")).isFile) {
        "Release keystore does not exist"
    }
    val defines = (project.findProperty("dart-defines") as? String).orEmpty()
        .split(',').filter { it.isNotBlank() }.associate {
            val entry = String(Base64.getDecoder().decode(it)).split('=', limit = 2)
            entry[0] to entry.getOrElse(1) { "" }
        }
    val publicUrls = mutableListOf("API_BASE_URL", "SUPABASE_URL")
    if (!defines["TERMS_OF_USE_URL"].isNullOrBlank()) publicUrls.add("TERMS_OF_USE_URL")
    publicUrls.forEach {
        val url = URI(defines[it].orEmpty())
        require(url.scheme == "https" && !url.host.isNullOrBlank() &&
            url.host !in listOf("localhost", "127.0.0.1", "10.0.2.2")) {
            "Android release requires a public HTTPS $it"
        }
    }
    require(!defines["TERMS_OF_USE_URL"].orEmpty().contains("apple.com/legal")) {
        "Android release requires Android terms, not the Apple EULA"
    }
    listOf("SUPABASE_PUBLISHABLE_KEY", "GOOGLE_SERVER_CLIENT_ID").forEach {
        require(!defines[it].isNullOrBlank()) { "Android release requires $it" }
    }
}

if (releaseRequested) validateAndroidRelease()
tasks.configureEach {
    if (name.contains("release", ignoreCase = true)) {
        doFirst { validateAndroidRelease() }
    }
}

android {
    namespace = "com.morethanhuman.curitalk"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    buildFeatures { compose = true }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.morethanhuman.curitalk"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            if (signingFile.exists()) {
                storeFile = releaseSigning.getProperty("storeFile")?.let { rootProject.file(it) }
                storePassword = releaseSigning.getProperty("storePassword")
                keyAlias = releaseSigning.getProperty("keyAlias")
                keyPassword = releaseSigning.getProperty("keyPassword")
            }
        }
    }
    buildTypes {
        release {
            proguardFiles("proguard-rules.pro")
            signingConfig = signingConfigs.getByName("release")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}


dependencies {
    implementation("androidx.glance:glance-appwidget:1.1.1")
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20240303")
}
