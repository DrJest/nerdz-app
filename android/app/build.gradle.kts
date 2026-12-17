import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// The upload key for Google Play, read from android/key.properties (never committed):
//   storePassword=…  keyPassword=…  keyAlias=upload  storeFile=/abs/path/nerdz-upload.jks
// A relative storeFile is resolved from the android/ folder. Without the file, release builds
// are signed with the debug key so `flutter run --release` works; tool/release.sh refuses that.
val keystoreFile = rootProject.file("key.properties")
val keystore = Properties().apply { if (keystoreFile.exists()) keystoreFile.inputStream().use(::load) }

android {
    namespace = "eu.nerdz.nerdz"
    // flutter_local_notifications 23 and androidx.core 1.19 need API 37
    compileSdk = maxOf(flutter.compileSdkVersion, 37)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // flutter_local_notifications needs core library desugaring
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    // `flutter build apk --target-platform=X` with a single platform (the F-Droid builds, one
    // APK per ABI) puts the engine and the app of that ABI only in the APK, but the native
    // libraries of the plugins of every ABI: the APK would claim ABIs it cannot run on, and
    // F-Droid could give it to the wrong devices. The libraries of the other ABIs are left out.
    // (Not with ndk.abiFilters: Flutter's Gradle plugin resets them to all its ABIs.)
    val abiOfPlatform = mapOf(
        "android-arm" to "armeabi-v7a",
        "android-arm64" to "arm64-v8a",
        "android-x64" to "x86_64",
    )
    val targetPlatforms = (project.findProperty("target-platform") as String?)?.split(",")
    if (targetPlatforms?.size == 1) {
        val abi = abiOfPlatform[targetPlatforms[0]] ?: error("unknown target platform ${targetPlatforms[0]}")
        packaging {
            jniLibs {
                excludes += (abiOfPlatform.values - abi).map { "lib/$it/**" }
            }
        }
    }

    defaultConfig {
        applicationId = "eu.nerdz.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (keystoreFile.exists()) {
            create("release") {
                storeFile = rootProject.file(keystore.getProperty("storeFile"))
                storePassword = keystore.getProperty("storePassword")
                keyAlias = keystore.getProperty("keyAlias")
                keyPassword = keystore.getProperty("keyPassword")
            }
        }
    }

    // No encrypted list of the dependencies in the signature of the APK: only Google can read
    // it, and F-Droid refuses APKs that carry it. The App Bundle for Play keeps it.
    dependenciesInfo {
        includeInApk = false
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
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
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

// Tink comes twice: tink-android from flutter_secure_storage (the Android keystore) and tink
// from the UnifiedPush connector (the decryption of the messages). Same classes, so the build
// fails on the duplicates: tink-android has everything both use.
configurations.all {
    resolutionStrategy.dependencySubstitution {
        substitute(module("com.google.crypto.tink:tink"))
            .using(module("com.google.crypto.tink:tink-android:1.24.0"))
            .because("tink-android is tink with the Android keystore integration")
    }
}
