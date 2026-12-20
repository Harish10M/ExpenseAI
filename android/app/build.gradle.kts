plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
}

val motionTest = project.hasProperty("motionTest") || project.hasProperty("MOTIONTEST")
val pixelChecks = project.findProperty("target")?.toString()?.endsWith("pixel_flows_test.dart") == true
val isStage1TestBuild = pixelChecks || motionTest || project.hasProperty("stage1Test") || project.hasProperty("STAGE1TEST") ||
    project.findProperty("target")?.toString()?.contains("integration_test") == true

// Isolated tests must not use production Firebase configuration.
if (file("google-services.json").exists() && !isStage1TestBuild) {
    apply(plugin = "com.google.gms.google-services")
    apply(plugin = "com.google.firebase.crashlytics")
}

@Suppress("DEPRECATION")
fun configureAndroid() = android {
    namespace = "com.expenseai.expense_tracker"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }


    defaultConfig {
        applicationId = "com.expenseai.expense_tracker"
        manifestPlaceholders["appLabel"] = if (pixelChecks) "Kharchu UI Checks" else if (motionTest) "Kharchu Motion Test" else if (isStage1TestBuild) "Kharchu Stage 1 Test" else "@string/app_name"
        if (isStage1TestBuild) {
            applicationIdSuffix = if (pixelChecks) ".motionchecks" else if (motionTest) ".motiontest" else ".stage1test"
        }
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        multiDexEnabled = true
    }

    // Production signing uses private credentials from the build environment.
    // A personal update needs the same certificate as the installed test app.
    val personalUpdate = providers.gradleProperty("kharchuPersonalUpdate").orNull == "true"
    val keyPath = providers.environmentVariable("KHARCHU_KEYSTORE").orNull
    val releaseKey = when {
        personalUpdate || isStage1TestBuild -> signingConfigs.getByName("debug")
        !keyPath.isNullOrBlank() -> signingConfigs.create("production") {
            storeFile = file(keyPath)
            storePassword = providers.environmentVariable("KHARCHU_STORE_PASSWORD").get()
            keyAlias = providers.environmentVariable("KHARCHU_KEY_ALIAS").get()
            keyPassword = providers.environmentVariable("KHARCHU_KEY_PASSWORD").get()
        }
        else -> null
    }
    if (releaseKey == null) {
        tasks.matching { it.name == "preReleaseBuild" }.configureEach {
            doFirst { error("A private KHARCHU_KEYSTORE and signing credentials are required for production.") }
        }
    }
    buildTypes {
        release {
            signingConfig = releaseKey
        }
    }
}

configureAndroid()
kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.0.4")
}
