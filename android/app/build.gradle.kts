import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val requireReleaseSigning = System.getenv("ANDROID_REQUIRE_RELEASE_SIGNING") == "true"
if (keystorePropertiesFile.exists()) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}
val releaseKeyAlias = keystoreProperties.getProperty("keyAlias")?.trim().orEmpty()
val releaseKeyPassword = keystoreProperties.getProperty("keyPassword")?.trim().orEmpty()
val releaseStoreFilePath = keystoreProperties.getProperty("storeFile")?.trim().orEmpty()
val releaseStorePassword = keystoreProperties.getProperty("storePassword")?.trim().orEmpty()
val hasReleaseKeystore =
    keystorePropertiesFile.exists() &&
        releaseKeyAlias.isNotEmpty() &&
        releaseKeyPassword.isNotEmpty() &&
        releaseStoreFilePath.isNotEmpty() &&
        releaseStorePassword.isNotEmpty() &&
        file(releaseStoreFilePath).exists()

if (requireReleaseSigning && !hasReleaseKeystore) {
    throw GradleException(
        "ANDROID_REQUIRE_RELEASE_SIGNING=true requires a complete android/key.properties " +
            "pointing to an existing upload keystore file.",
    )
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
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
                storeFile = file(releaseStoreFilePath)
                storePassword = releaseStorePassword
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
            // R8 shrinking stays on for store builds; proguard-rules.pro keeps
            // the classes Rust reaches over JNI and the platform channels.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

// Google Play's targetSdk floor for new apps and updates (#29).
val playTargetSdkFloor = 35
val resolvedTargetSdk = android.defaultConfig.targetSdk ?: 0
if (resolvedTargetSdk < playTargetSdkFloor) {
    throw GradleException(
        "targetSdk $resolvedTargetSdk is below Google Play's floor of $playTargetSdkFloor; " +
            "upgrade Flutter or set targetSdk explicitly in android/app/build.gradle.kts.",
    )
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
    // QR pairing scanner: CameraX live preview and frame analysis, decoded on
    // device by ZXing. No ML Kit or Google Play services: they send usage
    // telemetry, and the store privacy declaration is "Data Not Collected".
    val cameraxVersion = "1.4.2"
    implementation("androidx.camera:camera-core:$cameraxVersion")
    implementation("androidx.camera:camera-camera2:$cameraxVersion")
    implementation("androidx.camera:camera-lifecycle:$cameraxVersion")
    implementation("androidx.camera:camera-view:$cameraxVersion")
    implementation("com.google.zxing:core:3.5.3")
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
