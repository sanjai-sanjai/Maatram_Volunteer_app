plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}
if (file("google-services.json").exists() ||
    file("src/dev/google-services.json").exists() ||
    file("src/prod/google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}

gradle.taskGraph.whenReady {
    val runningProd = allTasks.any { it.name.contains("Prod", ignoreCase = true) }
    val runningDev = allTasks.any { it.name.contains("Dev", ignoreCase = true) }
    if (runningProd) {
        val prodGs = file("src/prod/google-services.json")
        if (!prodGs.exists() || !prodGs.readText().contains("\"maatram-volunteer-production\"")) {
            throw GradleException(
                "Missing or invalid flutter_app/android/app/src/prod/google-services.json for prod flavor (expected maatram-volunteer-production)."
            )
        }
    } else if (runningDev) {
        val devGs = if (file("src/dev/google-services.json").exists()) file("src/dev/google-services.json") else file("google-services.json")
        if (devGs.exists() && devGs.readText().contains("\"maatram-volunteer-production\"")) {
            throw GradleException(
                "Refusing to build dev flavor with production Firebase google-services.json."
            )
        }
    }
}

android {
    namespace = "org.maatram.maatram_volunteer_quest"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "org.maatram.maatram_volunteer_quest"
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

    flavorDimensions += "env"
    productFlavors {
        create("dev") {
            dimension = "env"
        }
        create("prod") {
            dimension = "env"
        }
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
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

val firebaseCoreExtra = rootProject.findProject(":firebase_core")?.extensions?.extraProperties
val firebaseBomVersion = if (firebaseCoreExtra != null && firebaseCoreExtra.has("FirebaseSDKVersion")) {
    firebaseCoreExtra.get("FirebaseSDKVersion")?.toString()
} else {
    null
}

dependencies {
    if (!firebaseBomVersion.isNullOrBlank()) {
        implementation(platform("com.google.firebase:firebase-bom:$firebaseBomVersion"))
    }
    implementation("com.google.firebase:firebase-messaging")
}
