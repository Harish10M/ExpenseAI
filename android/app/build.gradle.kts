plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
}

val isStage1TestBuild = project.hasProperty("stage1Test") || project.hasProperty("STAGE1TEST") ||
    project.findProperty("target")?.toString()?.contains("integration_test") == true

// Isolated tests must not use production Firebase configuration.
if (file("google-services.json").exists() && !isStage1TestBuild) {
    apply(plugin = "com.google.gms.google-services")
    apply(plugin = "com.google.firebase.crashlytics")
}

android {
    namespace = "com.expenseai.expense_tracker"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "com.expenseai.expense_tracker"
        manifestPlaceholders["appLabel"] = if (isStage1TestBuild) "Kharchu Stage 1 Test" else "@string/app_name"
        if (isStage1TestBuild) {
            applicationIdSuffix = ".stage1test"
        }
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        multiDexEnabled = true
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.0.4")
}
