plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "io.vezz.doppio"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "io.vezz.doppio"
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

    // Store uploads use a private upload key supplied by the release operator.
    // The existing debug-signed release remains available for preview builds.
    val storeRelease = System.getenv("DOPPIO_STORE_RELEASE") == "1"
    if (storeRelease) {
        fun requiredEnvironment(name: String): String =
            System.getenv(name)?.takeIf { it.isNotBlank() }
                ?: error("$name is required for a Doppio store release")

        signingConfigs.create("store") {
            storeFile = file(requiredEnvironment("DOPPIO_UPLOAD_KEYSTORE"))
            require(storeFile!!.isFile) { "DOPPIO_UPLOAD_KEYSTORE does not point to a file" }
            storePassword = requiredEnvironment("DOPPIO_UPLOAD_STORE_PASSWORD")
            keyAlias = requiredEnvironment("DOPPIO_UPLOAD_KEY_ALIAS")
            keyPassword = requiredEnvironment("DOPPIO_UPLOAD_KEY_PASSWORD")
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (storeRelease) "store" else "debug")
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
