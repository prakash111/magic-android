import java.util.Properties

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}

android {
    namespace = "com.example.magicai_mobile"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }
    defaultConfig {
        applicationId = "com.example.magicai_mobile"
        minSdk = maxOf(23, flutter.minSdkVersion)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        if (project.findProperty("split-per-abi")?.toString()?.toBoolean() != true) {
            ndk {
                // Target physical Android devices (arm64-v8a, armeabi-v7a) and exclude
                // x86/x86_64 unless explicitly enabled for emulator testing.
                val includeEmulatorAbis =
                    System.getenv("MAGICAI_INCLUDE_X86_64")?.equals("true", ignoreCase = true) == true ||
                        project.findProperty("includeEmulatorAbis")?.toString()?.equals("true", ignoreCase = true) == true
                abiFilters.clear()
                if (includeEmulatorAbis) {
                    abiFilters += listOf("arm64-v8a", "armeabi-v7a", "x86_64")
                } else {
                    abiFilters += listOf("arm64-v8a", "armeabi-v7a")
                }
            }
        }
    }
    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties.getProperty("keyAlias")
            keyPassword = keystoreProperties.getProperty("keyPassword")
            storeFile = keystoreProperties.getProperty("storeFile")?.let { file(it) }
            storePassword = keystoreProperties.getProperty("storePassword")
        }
    }
    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
    packaging {
        resources {
            excludes += listOf(
                "META-INF/AL2.0",
                "META-INF/LGPL2.1",
                "META-INF/DEPENDENCIES",
                "META-INF/LICENSE",
                "META-INF/LICENSE.txt",
                "META-INF/LICENSE.md",
                "META-INF/NOTICE",
                "META-INF/NOTICE.txt",
                "META-INF/NOTICE.md",
                "DebugProbesKt.bin",
            )
        }
    }
}

kotlin {
    compilerOptions { jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17 }
}

flutter { source = "../.." }

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

gradle.taskGraph.whenReady {
    if (allTasks.any { it.name.contains("Release", ignoreCase = true) }) {
        require(keystorePropertiesFile.exists()) { "Release signing requires android/key.properties." }
        listOf("storeFile", "storePassword", "keyAlias", "keyPassword").forEach {
            require(!keystoreProperties.getProperty(it).isNullOrBlank()) { "Missing release signing property: $it" }
        }
    }
}
