import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasReleaseKeystore = keystorePropertiesFile.exists()
if (hasReleaseKeystore) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}

android {
    namespace = "dev.caskade.caskade_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "dev.caskade.app"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseKeystore) {
                signingConfigs.getByName("release")
            } else {
                // Local development fallback; CI release builds always supply key.properties.
                signingConfigs.getByName("debug")
            }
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

val skipRustAndroidBuild = System.getenv("CASKADE_SKIP_RUST_BUILD") == "1"

fun registerRustAndroidBuildTask(
    taskName: String,
    profile: String,
) = tasks.register<Exec>(taskName) {
    group = "build"
    description = "Compiles rust/ (caskade-companion-bridge) into Android jniLibs ($profile)."
    workingDir = rootProject.projectDir.parentFile
    doFirst {
        val ndkPath = runCatching { android.ndkDirectory.absolutePath }.getOrNull()
        if (!ndkPath.isNullOrBlank()) {
            environment("ANDROID_NDK_HOME", ndkPath)
        }
        val minSdkValue = android.defaultConfig.minSdk?.toString() ?: "24"
        environment("CASKADE_ANDROID_MIN_SDK", minSdkValue)
    }
    commandLine(
        "bash",
        "scripts/build-rust-android.sh",
        "--profile",
        profile,
    )
    onlyIf { !skipRustAndroidBuild }
}

val buildRustAndroidDebug = registerRustAndroidBuildTask("buildRustAndroidDebug", "debug")
val buildRustAndroidRelease = registerRustAndroidBuildTask("buildRustAndroidRelease", "release")

tasks.configureEach {
    when (name) {
        "mergeDebugJniLibFolders" -> dependsOn(buildRustAndroidDebug)
        "mergeProfileJniLibFolders", "mergeReleaseJniLibFolders" -> dependsOn(buildRustAndroidRelease)
    }
}
